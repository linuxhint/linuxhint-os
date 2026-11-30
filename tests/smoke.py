#!/usr/bin/env python3
"""Boot a LinuxHint OS qcow2 headless in QEMU/KVM and run smoke tests.

Talks to the VM over its serial console, so the image needs
`console=ttyS0` on the kernel command line (CI adds it to the test disk
only) and a user that can log in with a password.

    sudo SMOKE_PASSWORD=... python3 tests/smoke.py output/qcow2/disk.qcow2

Add --rollback to also run the forced-failure test: build a deliberately
broken update inside the VM, switch to it, restart, and confirm the system
returns to the working version by itself.

Add --screenshots DIR to save PNG screenshots of the login screen and of
the desktop (the test user is logged in automatically for that).

Exit code 0 means every check passed. The full console log is written to
smoke-console.log.
"""
import glob
import json
import os
import re
import shutil
import socket
import sys
import tempfile

import pexpect

USER = os.environ.get("SMOKE_USER", "linuxhint")
PASSWORD = os.environ["SMOKE_PASSWORD"]
BOOT_TIMEOUT = int(os.environ.get("SMOKE_BOOT_TIMEOUT", "900"))

# (description, shell command). A check passes when the command exits 0.
CHECKS = [
    ("OS identifies as LinuxHint OS", "grep -qx 'ID=linuxhint' /etc/os-release && grep -qx 'NAME=\"LinuxHint OS\"' /etc/os-release"),
    ("Still Fedora-compatible (ID_LIKE)", "grep -qx 'ID_LIKE=fedora' /etc/os-release"),
    ("Reaches the graphical target", "timeout 300 bash -c 'until systemctl is-active -q graphical.target; do sleep 3; done'"),
    ("Login screen service is running", "systemctl is-active -q display-manager.service"),
    ("bootc sees the LinuxHint image", "sudo bootc status --format=json | grep -q 'linuxhint-os'"),
    ("System files are read-only", "! sudo touch /usr/lh-smoke-test 2>/dev/null"),
    ("Home is writable", "touch ~/lh-smoke-test && rm ~/lh-smoke-test"),
    ("Flatpak works", "flatpak remotes >/dev/null"),
    ("Flathub is the app source", "timeout 180 bash -c 'until flatpak remotes --columns=name | grep -qx flathub; do sleep 3; done' || { flatpak remotes --show-disabled; sudo journalctl -u linuxhint-flatpak-setup.service --no-pager -o cat | tail -n 20; false; }"),
    ("App search works", "sudo flatpak update --appstream -y >/dev/null 2>&1; timeout 240 bash -c 'until sudo flatpak search firefox 2>/dev/null | grep -qi firefox; do sleep 10; done'"),
    ("First-boot wizard is skipped when an account exists", "test -e /etc/plasma-setup-done"),
    ("Printing service is available", "systemctl is-active -q cups.socket"),
    ("Printer and scanner drivers are installed", "rpm -q gutenprint hplip foomatic-db-ppds splix printer-driver-brlaser sane-airscan ipp-usb >/dev/null"),
    ("Boot health check passed (green)", "timeout 240 bash -c 'until systemctl is-active -q greenboot-healthcheck.service; do sleep 3; done'"),
    ("Background updates are scheduled", "systemctl is-enabled -q bootc-fetch-apply-updates.timer"),
    ("Updates never restart the computer by themselves", "! systemctl show -p ExecStart bootc-fetch-apply-updates.service | grep -q -- --apply"),
    ("Signature checking is enforced for OS updates", "timeout 60 bash -c 'until sudo bootc status --format=json | grep -q containerPolicy; do sleep 5; done' || { sudo journalctl -u linuxhint-enforce-signatures.service --no-pager -o cat | tail -n 25; sudo bootc status --format=json | head -c 600; false; }"),
    ("Other registries still work (policy only restricts our image)", "podman pull -q quay.io/fedora/fedora-minimal:latest >/dev/null"),
    ("Network is up", "timeout 120 bash -c 'until curl -fsS -o /dev/null https://fedoraproject.org/static/hotspot.txt; do sleep 5; done'"),
    ("Unsigned LinuxHint image is refused", "IMG=$(sudo bootc status --format=json | python3 -c 'import json,sys; print(json.load(sys.stdin)[\"spec\"][\"image\"][\"image\"])'); sudo podman pull \"$IMG\" 2>&1 | tee /dev/stderr | grep -qi 'signature'"),
]

# Run only when the tool exists in the image (added in later phases).
OPTIONAL_CHECKS = [
    ("lh status works", "lh", "lh status && sudo lh status --json | python3 -c 'import json,sys; json.load(sys.stdin)'"),
    ("lh doctor finds no failures", "lh", "sudo lh doctor"),
    ("Unknown commands suggest lh install", "lh", "bash -ic 'declare -f command_not_found_handle' 2>/dev/null | grep -q 'lh install' || { ls -la /etc/profile.d/ | tail -n 6; bash -ic 'declare -f command_not_found_handle' 2>&1 | head -n 8; false; }"),
    ("Distrobox is available for lh box", "lh", "command -v distrobox >/dev/null && lh box list >/dev/null"),
]


def firmware():
    """Find UEFI firmware (code, vars template) on the host."""
    pairs = [
        ("/usr/share/OVMF/OVMF_CODE_4M.fd", "/usr/share/OVMF/OVMF_VARS_4M.fd"),
        ("/usr/share/OVMF/OVMF_CODE.fd", "/usr/share/OVMF/OVMF_VARS.fd"),
        ("/usr/share/edk2/ovmf/OVMF_CODE.fd", "/usr/share/edk2/ovmf/OVMF_VARS.fd"),
    ]
    for code, variables in pairs:
        if os.path.exists(code) and os.path.exists(variables):
            return code, variables
    sys.exit(f"No UEFI firmware found. Looked at: {pairs}; have: {glob.glob('/usr/share/OVMF/*')}")


def run(vm, command, timeout=360):
    """Run a command in the VM shell, return (exit code, output)."""
    # "$?" is expanded by the guest, so the echoed command line never
    # matches the marker regex, only the real result does.
    vm.sendline(f"{command}; echo \"LH-RC=$?=END\"")
    vm.expect(r"LH-RC=(\d+)=END", timeout=timeout)
    return int(vm.match.group(1)), clean(vm.before)


# Terminal control sequences (shell integration marks, colours) and kernel
# messages that land on the serial console between our output.
NOISE = re.compile(r"\x1b\][^\x07\x1b]*(?:\x07|\x1b\\)|\x1b\[[0-9;?]*[A-Za-z]|^\[ *\d+\.\d+\] .*$", re.M)


def clean(text):
    text = NOISE.sub("", text or "").replace("\r", "")
    return "\n".join(line for line in text.split("\n") if line.strip())


QMP_SOCKET = "/tmp/lh-smoke-qmp.sock"


def qmp(*commands):
    """Send commands to the QEMU monitor. Returns False on any error."""
    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as monitor:
            monitor.settimeout(30)
            monitor.connect(QMP_SOCKET)
            stream = monitor.makefile("rw")
            stream.readline()  # greeting
            for command in ({"execute": "qmp_capabilities"},) + commands:
                stream.write(json.dumps(command) + "\n")
                stream.flush()
                while True:
                    reply = json.loads(stream.readline())
                    if "return" in reply or "error" in reply:
                        break
                if "error" in reply:
                    print(f"  monitor command failed: {reply['error']}", flush=True)
                    return False
        return True
    except (OSError, ValueError) as error:
        print(f"  monitor command failed: {error}", flush=True)
        return False


def screenshot(path):
    """Save what is on the VM's screen as a PNG."""
    ok = qmp({"execute": "screendump", "arguments": {"filename": os.path.abspath(path), "format": "png"}})
    if ok:
        print(f"  screenshot saved: {path}", flush=True)
    return ok


def press(*keys):
    """Press a key combination on the VM's keyboard."""
    return qmp({"execute": "send-key", "arguments": {"keys": [{"type": "qcode", "data": key} for key in keys]}})


def take_screenshots(vm, directory):
    """Login screen first, then log the test user in automatically and walk
    through the desktop. Informational: never fails the run."""
    os.makedirs(directory, exist_ok=True)

    def shot(name, wait=6):
        run(vm, f"sleep {wait}")
        screenshot(os.path.join(directory, name))

    shot("01-login-screen.png", 15)

    # Works for both login managers Fedora KDE has shipped (same file format).
    autologin = "[Autologin]\\nUser=%s\\nSession=plasma\\n" % USER
    run(vm, "sudo mkdir -p /etc/sddm.conf.d /etc/plasmalogin.conf.d"
            f" && printf '{autologin}' | sudo tee /etc/sddm.conf.d/90-test-autologin.conf /etc/plasmalogin.conf.d/90-test-autologin.conf >/dev/null")
    _, output = run(vm, "systemctl show -p Id --value display-manager.service; sudo systemctl restart display-manager.service")
    print(f"  login manager: {output.strip().splitlines()[-1] if output.strip() else 'unknown'}", flush=True)
    rc, _ = run(vm, f"timeout 180 bash -c 'until pgrep -u {USER} -x plasmashell >/dev/null; do sleep 3; done'", timeout=240)
    print(f"{'PASS' if rc == 0 else 'WARN'}  desktop session started for screenshots", flush=True)
    shot("02-first-login.png", 50)

    # Start things inside the desktop session through the user's systemd
    # manager, which already has the session's display and bus settings.
    def in_session(command, wait=False):
        mode = "--wait --pipe" if wait else "--collect"
        return run(vm, f"systemd-run --user --quiet {mode} {command} 2>&1", timeout=180)

    def step(name, command):
        rc, output = in_session(command, wait=True)
        print(f"{'PASS' if rc == 0 else 'WARN'}  {name}", flush=True)
        if rc != 0:
            print(re.sub(r"(?m)^", "      ", output.strip()[-600:]), flush=True)

    for number in range(1, 5):
        press("alt", "right")
        shot(f"03-welcome-page-{number}.png", 4)

    run(vm, "pkill -x plasma-welcome; true")
    shot("04-desktop.png", 8)

    press("meta_l")
    shot("05-start-menu.png", 6)
    press("esc")

    in_session("/usr/libexec/linuxhint/updates-app")
    shot("06-updates.png", 15)
    run(vm, "pkill -x kdialog; true")

    in_session("dolphin")
    shot("07-files.png", 12)
    run(vm, "pkill -x dolphin; true")

    in_session("plasma-discover")
    shot("08-app-store.png", 40)
    run(vm, "pkill -x plasma-discover; true")

    step("switch to the Mac-style layout", "/usr/libexec/linuxhint/welcome-layout layout mac")
    shot("09-mac-layout.png", 20)
    step("switch to dark colours", "/usr/libexec/linuxhint/welcome-layout colours dark")
    shot("10-mac-dark.png", 20)
    step("switch back to light colours", "/usr/libexec/linuxhint/welcome-layout colours light")
    step("switch back to the Windows-style layout", "/usr/libexec/linuxhint/welcome-layout layout windows")
    shot("11-back-to-default.png", 20)

    _, output = run(vm, "free -m | sed -n 2p; uptime")
    print(f"  memory and load with desktop running: {output.strip()}", flush=True)

    # Last, because it takes over the screen: the first-boot wizard, as on a
    # PC that has no account yet.
    run(vm, "sudo rm -f /etc/plasma-setup-done; sudo systemctl stop display-manager.service;"
            " sudo systemctl start --no-block plasma-setup.service")
    shot("12-first-boot-wizard.png", 45)
    # What the wizard had to say, and the pictures it looks for.
    _, text = run(vm, "ls -lZ /usr/share/wallpapers/Next/contents/images /usr/share/wallpapers/Next/contents/images_dark 2>&1 | head -n 12;"
                      " file /usr/share/wallpapers/Next/contents/images/5120x2880.png;"
                      " sudo journalctl -b --no-pager -o cat _COMM=plasma-setup 2>/dev/null | tail -n 25;"
                      " systemctl status plasma-setup.service --no-pager 2>&1 | head -n 12; true")
    print("First-boot wizard diagnostics:\n" + text, flush=True)
    run(vm, "sudo touch /etc/plasma-setup-done; sudo systemctl stop --no-block plasma-setup.service; true", timeout=120)


def login(vm):
    """Log in on the serial console and set up a quiet shell with sudo."""
    vm.sendline(USER)
    vm.expect("Password:")
    vm.sendline(PASSWORD)
    vm.expect(r"[$#] ")
    vm.sendline("stty -echo cols 250; export TERM=dumb; bind 'set enable-bracketed-paste off' 2>/dev/null")
    vm.expect(r"[$#] ")
    # Let the test user use sudo without a password for the rest of the run
    # (the run is longer than sudo's five-minute memory). Test VM only.
    vm.sendline("sudo -n true 2>/dev/null && echo SUDO-READY || sudo -v")
    if vm.expect(["SUDO-READY", "password"]) == 1:
        vm.sendline(PASSWORD)
        vm.expect(r"[$#] ")
        vm.sendline(f"echo '{USER} ALL=(ALL) NOPASSWD: ALL' | sudo tee /etc/sudoers.d/90-smoke-test >/dev/null; echo SUDO-READY")
        vm.expect("SUDO-READY")
    vm.expect(r"[$#] ")


BROKEN_IMAGE = "localhost/lh-broken:latest"
BROKEN_CONTAINERFILE = r"""FROM localhost/bootc
RUN mkdir -p /etc/greenboot/check/required.d && printf '#!/bin/bash\necho forced failure for the rollback test\nexit 1\n' > /etc/greenboot/check/required.d/00-forced-failure.sh && chmod 0755 /etc/greenboot/check/required.d/00-forced-failure.sh
"""


def rollback_test(vm):
    """Switch to an update whose health check always fails, restart, and
    confirm the system comes back on the working version. Returns a list of
    failure descriptions (empty means it worked)."""
    steps = [
        ("copy the running OS image into container storage", "sudo bootc image copy-to-storage", 1200),
        ("write the broken update's Containerfile", f"printf '%s' {shell_quote(BROKEN_CONTAINERFILE)} > /tmp/Containerfile.broken", 60),
        ("build the broken update", f"sudo podman build -q -t {BROKEN_IMAGE} -f /tmp/Containerfile.broken /tmp", 1200),
        ("switch to the broken update", f"sudo bootc switch --transport containers-storage {BROKEN_IMAGE}", 1200),
        ("broken update is staged for next boot", f"sudo bootc status --format=json | grep -q lh-broken", 120),
    ]
    for name, command, timeout in steps:
        rc, output = run(vm, command, timeout=timeout)
        print(f"{'PASS' if rc == 0 else 'FAIL'}  rollback: {name}", flush=True)
        if rc != 0:
            print(re.sub(r"(?m)^", "      ", output.strip()[-3000:]), flush=True)
            return [f"rollback: {name}"]

    print("Restarting into the broken update...", flush=True)
    vm.sendline("sudo systemctl reboot")

    # Each boot ends at a login prompt (or restarts before reaching it, when
    # the health check fails). Wait until a login prompt stays put for four
    # minutes: that boot is the one that survived.
    prompts = 0
    vm.expect(r"login: ", timeout=BOOT_TIMEOUT)
    prompts += 1
    while prompts < 12:
        try:
            vm.expect(r"login: ", timeout=240)
            prompts += 1
            print(f"  system restarted again (login prompt #{prompts})", flush=True)
        except pexpect.TIMEOUT:
            break
    else:
        return ["rollback: system kept restarting and never settled"]

    vm.sendline("")
    vm.expect(r"login: ", timeout=60)
    login(vm)

    failures = []
    final = [
        ("back on the working version (broken update not booted)",
         "sudo bootc status --format=json | python3 -c \"import json,sys; d=json.load(sys.stdin); sys.exit('lh-broken' in json.dumps(d['status']['booted']))\""),
        ("forced-failure check is gone from the running system", "test ! -e /etc/greenboot/check/required.d/00-forced-failure.sh"),
        ("health check is green again", "timeout 240 bash -c 'until systemctl is-active -q greenboot-healthcheck.service; do sleep 3; done'"),
        ("login screen is running", "systemctl is-active -q display-manager.service"),
    ]
    for name, command in final:
        rc, output = run(vm, command)
        print(f"{'PASS' if rc == 0 else 'FAIL'}  rollback: {name}", flush=True)
        if rc != 0:
            failures.append(f"rollback: {name}")
            print(re.sub(r"(?m)^", "      ", output.strip()[-3000:]), flush=True)

    # Evidence for the log, informational.
    for command in (
        "sudo bootc status | cat",
        "sudo journalctl -u greenboot-healthcheck.service --no-pager -b -1 2>/dev/null | tail -n 25",
        "sudo grub2-editenv - list 2>/dev/null | cat",
    ):
        _, output = run(vm, command)
        print(f"--- {command}\n{output.strip()[-2500:]}", flush=True)
    print(f"Login prompts seen after switching: {prompts}", flush=True)
    return failures


def shell_quote(text):
    return "'" + text.replace("'", "'\"'\"'") + "'"


def main():
    disk = sys.argv[1]
    code, vars_template = firmware()
    workdir = tempfile.mkdtemp(prefix="lh-smoke-")
    variables = os.path.join(workdir, "vars.fd")
    shutil.copy(vars_template, variables)

    qemu = [
        "qemu-system-x86_64",
        "-machine", "q35,accel=kvm",
        "-cpu", "host",
        "-smp", "4",
        "-m", "6144",
        "-drive", f"if=pflash,format=raw,readonly=on,file={code}",
        "-drive", f"if=pflash,format=raw,file={variables}",
        "-drive", f"if=virtio,format=qcow2,file={disk}",
        "-nic", "user,model=virtio-net-pci",
        "-device", "virtio-vga",
        "-display", "none",
        "-monitor", "none",
        "-serial", "stdio",
        "-qmp", f"unix:{QMP_SOCKET},server=on,wait=off",
    ]
    if os.path.exists(QMP_SOCKET):
        os.remove(QMP_SOCKET)
    log = open("smoke-console.log", "w", encoding="utf-8", errors="replace")
    vm = pexpect.spawn(qemu[0], qemu[1:], encoding="utf-8", codec_errors="replace", timeout=120)
    vm.logfile_read = log

    failed = []
    try:
        print(f"Booting {disk} (up to {BOOT_TIMEOUT}s)...", flush=True)
        vm.expect(r"login: ", timeout=BOOT_TIMEOUT)
        login(vm)
        print("Logged in over serial console.", flush=True)

        checks = list(CHECKS)
        for name, tool, command in OPTIONAL_CHECKS:
            rc, _ = run(vm, f"command -v {tool} >/dev/null")
            if rc == 0:
                checks.append((name, command))
            else:
                print(f"SKIP  {name} ({tool} not in this image yet)", flush=True)

        for name, command in checks:
            rc, output = run(vm, command)
            status = "PASS" if rc == 0 else "FAIL"
            print(f"{status}  {name}", flush=True)
            if rc != 0:
                failed.append(name)
                print(re.sub(r"(?m)^", "      ", output.strip()), flush=True)

        # Informational only: units that failed during boot.
        _, output = run(vm, "systemctl --failed --no-legend --plain | cat")
        print("Failed units (informational):", output.strip() or "none", flush=True)

        if "--screenshots" in sys.argv:
            take_screenshots(vm, sys.argv[sys.argv.index("--screenshots") + 1])

        if "--rollback" in sys.argv and not failed:
            failed.extend(rollback_test(vm))

        vm.sendline("sudo systemctl poweroff")
        try:
            vm.expect(pexpect.EOF, timeout=120)
        except pexpect.TIMEOUT:
            pass
    except (pexpect.TIMEOUT, pexpect.EOF) as error:
        print(f"FAIL  VM did not respond as expected: {type(error).__name__}", flush=True)
        print("Last console output:", flush=True)
        print((vm.before or "")[-3000:], flush=True)
        failed.append("boot/console")
    finally:
        vm.close(force=True)
        log.close()
        shutil.rmtree(workdir, ignore_errors=True)

    if failed:
        print(f"\n{len(failed)} check(s) failed: {', '.join(failed)}")
        sys.exit(1)
    print("\nAll smoke checks passed.")


if __name__ == "__main__":
    main()
