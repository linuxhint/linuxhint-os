#!/usr/bin/env python3
"""Boot a LinuxHint OS qcow2 headless in QEMU/KVM and run smoke tests.

Talks to the VM over its serial console, so the image needs
`console=ttyS0` on the kernel command line (CI adds it to the test disk
only) and a user that can log in with a password.

    sudo SMOKE_PASSWORD=... python3 tests/smoke.py output/qcow2/disk.qcow2

Add --rollback to also run the forced-failure test: build a deliberately
broken update inside the VM, switch to it, restart, and confirm the system
returns to the working version by itself.

Exit code 0 means every check passed. The full console log is written to
smoke-console.log.
"""
import glob
import os
import re
import shutil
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
    ("lh status works", "lh", "lh status"),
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
    return int(vm.match.group(1)), vm.before


def login(vm):
    """Log in on the serial console and set up a quiet shell with sudo."""
    vm.sendline(USER)
    vm.expect("Password:")
    vm.sendline(PASSWORD)
    vm.expect(r"[$#] ")
    vm.sendline("stty -echo cols 250; export TERM=dumb; bind 'set enable-bracketed-paste off' 2>/dev/null")
    vm.expect(r"[$#] ")
    # Cache sudo credentials once so later checks can use sudo.
    vm.sendline("sudo -v")
    vm.expect("password")
    vm.sendline(PASSWORD)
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
    disk = [a for a in sys.argv[1:] if not a.startswith('--')][0]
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
    ]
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
