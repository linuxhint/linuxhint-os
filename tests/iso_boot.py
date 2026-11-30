#!/usr/bin/env python3
"""Boot an installer ISO in QEMU/KVM and photograph it.

    sudo python3 tests/iso_boot.py path/to/installer.iso screenshots-dir
    sudo python3 tests/iso_boot.py path/to/live.iso screenshots-dir --install

Without --install: starts the ISO with an empty 40 GB disk attached, lets
the boot menu run its default entry, and saves a screenshot every 30
seconds while the installer starts. Nothing is installed.

With --install (live ISO only): also clicks through the installer, waits
for the installation to finish, shuts the live system down, then starts
the virtual machine again from its disk alone and photographs what comes
up. That proves the ISO can put a system on a disk that starts by itself.

The test fails when the virtual machine stops by itself, when a screenshot
cannot be taken, or when a screen that should show something is blank.
Whether the screens look right is for a person to judge from the pictures.
"""
import hashlib
import os
import shutil
import subprocess
import sys
import tempfile
import time
import zlib

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
os.environ.setdefault("SMOKE_PASSWORD", "unused")  # smoke.py wants one; nothing logs in here
import smoke  # noqa: E402  (firmware lookup and monitor helpers)

SHOTS = int(os.environ.get("ISO_SHOTS", "16"))   # one every 30 seconds
INTERVAL = 30
WIDTH, HEIGHT = 1280, 800

# The installer's pages, as (name, x, y, seconds to wait afterwards): where
# to click on the 1280x800 screen. A screenshot follows each click.
WALK = [
    ("welcome-next", 407, 757, 12),
    ("method-next", 407, 757, 12),
    ("storage-next", 407, 757, 12),
    ("review-install", 458, 757, 8),
]
INSTALL_TIMEOUT = 30 * 60
INSTALLED_SHOTS = 10


def is_blank(path):
    """True when a PNG is one flat colour (its pixel data squeezes to almost nothing)."""
    with open(path, "rb") as image:
        data = image.read()
    return len(data) < 20000 and len(zlib.compress(data)) < 12000


def digest(path):
    with open(path, "rb") as image:
        return hashlib.sha256(image.read()).hexdigest()


def click(x, y):
    """Click the left mouse button at a point of the screen."""
    def event(kind, **data):
        return {"type": kind, "data": data}
    return smoke.qmp(
        {"execute": "input-send-event", "arguments": {"events": [
            event("abs", axis="x", value=int(x * 32767 / WIDTH)),
            event("abs", axis="y", value=int(y * 32767 / HEIGHT)),
        ]}},
        {"execute": "input-send-event", "arguments": {"events": [
            event("btn", button="left", down=True)]}},
        {"execute": "input-send-event", "arguments": {"events": [
            event("btn", button="left", down=False)]}},
    )


def start_vm(code, variables, disk, iso=None):
    if os.path.exists(smoke.QMP_SOCKET):
        os.remove(smoke.QMP_SOCKET)
    command = [
        "qemu-system-x86_64",
        "-machine", "q35,accel=kvm",
        "-cpu", "host",
        "-smp", "4",
        "-m", "8192",
        "-drive", f"if=pflash,format=raw,readonly=on,file={code}",
        "-drive", f"if=pflash,format=raw,file={variables}",
        "-drive", f"if=virtio,format=qcow2,file={disk}",
        "-nic", "user,model=virtio-net-pci",
        "-device", "virtio-vga",
        "-device", "qemu-xhci",
        "-device", "usb-tablet",
        "-display", "none",
        "-monitor", "none",
        "-serial", "null",
        "-qmp", f"unix:{smoke.QMP_SOCKET},server=on,wait=off",
    ]
    if iso:
        command += [
            "-drive", f"if=none,id=cd,media=cdrom,readonly=on,format=raw,file={iso}",
            "-device", "virtio-scsi-pci",
            "-device", "scsi-cd,drive=cd,bootindex=0",
        ]
    return subprocess.Popen(command)


def stop_vm(vm, polite=False):
    """Stop the virtual machine. polite: press its power button and wait first."""
    if vm.poll() is not None:
        return
    if polite:
        smoke.qmp({"execute": "system_powerdown"})
        try:
            vm.wait(timeout=60)
            return
        except subprocess.TimeoutExpired:
            # The desktop asks before shutting down; Enter confirms.
            smoke.press("ret")
        try:
            vm.wait(timeout=180)
            return
        except subprocess.TimeoutExpired:
            print("  the live system did not shut down by itself, stopping it", flush=True)
    vm.kill()
    vm.wait()


def watch(vm, outdir, prefix, count, failed):
    """Take `count` screenshots, 30 seconds apart. Returns the last one."""
    last = None
    for number in range(1, count + 1):
        time.sleep(INTERVAL)
        if vm.poll() is not None:
            failed.append(f"the virtual machine stopped by itself (exit {vm.returncode})")
            return None
        last = os.path.join(outdir, f"{prefix}-{number:02d}.png")
        if not smoke.screenshot(last):
            failed.append(f"could not take screenshot {prefix}-{number:02d}")
            last = None
    return last


def install(vm, outdir, failed):
    """Click through the installer and wait until the screen stops changing."""
    for number, (name, x, y, wait) in enumerate(WALK, 1):
        click(x, y)
        time.sleep(wait)
        smoke.screenshot(os.path.join(outdir, f"walk-{number:02d}-{name}.png"))

    # While it installs, a spinner turns. Three equal screenshots in a row
    # mean it has finished (or stopped with a message).
    started = time.time()
    seen = []
    while time.time() - started < INSTALL_TIMEOUT:
        time.sleep(INTERVAL)
        if vm.poll() is not None:
            failed.append(f"the virtual machine stopped during the installation (exit {vm.returncode})")
            return
        path = os.path.join(outdir, f"install-{len(seen) + 1:02d}.png")
        if not smoke.screenshot(path):
            failed.append("could not take a screenshot during the installation")
            return
        seen.append(digest(path))
        if len(seen) >= 3 and len(set(seen[-3:])) == 1:
            minutes = (time.time() - started) / 60
            print(f"  the installer's screen is still after {minutes:.0f} minutes", flush=True)
            return
    failed.append("the installation did not finish in time")


def main():
    iso, outdir = sys.argv[1], sys.argv[2]
    do_install = "--install" in sys.argv
    os.makedirs(outdir, exist_ok=True)
    code, vars_template = smoke.firmware()
    workdir = tempfile.mkdtemp(prefix="lh-iso-")
    variables = os.path.join(workdir, "vars.fd")
    shutil.copy(vars_template, variables)
    disk = os.path.join(workdir, "target.qcow2")
    subprocess.run(["qemu-img", "create", "-q", "-f", "qcow2", disk, "40G"], check=True)

    failed = []
    vm = start_vm(code, variables, disk, iso)
    try:
        time.sleep(5)
        smoke.press("ret")  # skip the boot menu's countdown
        last = watch(vm, outdir, "installer", SHOTS, failed)
        if last and is_blank(last):
            failed.append("the screen is still blank after the wait")

        if do_install and not failed:
            install(vm, outdir, failed)
            stop_vm(vm, polite=True)
            subprocess.run(["qemu-img", "info", disk], check=False)

            print("Starting the installed system from its disk...", flush=True)
            vm = start_vm(code, variables, disk)
            last = watch(vm, outdir, "installed", INSTALLED_SHOTS, failed)
            if last and is_blank(last):
                failed.append("the installed system shows a blank screen")
    finally:
        stop_vm(vm)
        shutil.rmtree(workdir, ignore_errors=True)

    for problem in failed:
        print(f"FAIL: {problem}", flush=True)
    if failed:
        sys.exit(1)
    print(f"PASS: screenshots are in {outdir}", flush=True)


if __name__ == "__main__":
    main()
