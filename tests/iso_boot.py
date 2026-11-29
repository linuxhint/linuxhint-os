#!/usr/bin/env python3
"""Boot an installer ISO in QEMU/KVM and photograph the installer.

    sudo python3 tests/iso_boot.py path/to/installer.iso screenshots-dir

Starts the ISO with an empty 40 GB disk attached, lets the boot menu run
its default entry, and saves a screenshot every 30 seconds while the
installer starts. Nothing is installed.

The test fails when the virtual machine stops by itself, when a screenshot
cannot be taken, or when the screen is still blank at the end. Whether the
installer looks right is for a person to judge from the pictures.
"""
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

SHOTS = 16          # one every 30 seconds: 8 minutes
INTERVAL = 30


def is_blank(path):
    """True when a PNG is one flat colour (its pixel data squeezes to almost nothing)."""
    with open(path, "rb") as image:
        data = image.read()
    return len(data) < 20000 and len(zlib.compress(data)) < 12000


def main():
    iso, outdir = sys.argv[1], sys.argv[2]
    os.makedirs(outdir, exist_ok=True)
    code, vars_template = smoke.firmware()
    workdir = tempfile.mkdtemp(prefix="lh-iso-")
    variables = os.path.join(workdir, "vars.fd")
    shutil.copy(vars_template, variables)
    disk = os.path.join(workdir, "target.qcow2")
    subprocess.run(["qemu-img", "create", "-q", "-f", "qcow2", disk, "40G"], check=True)

    if os.path.exists(smoke.QMP_SOCKET):
        os.remove(smoke.QMP_SOCKET)
    vm = subprocess.Popen([
        "qemu-system-x86_64",
        "-machine", "q35,accel=kvm",
        "-cpu", "host",
        "-smp", "4",
        "-m", "6144",
        "-drive", f"if=pflash,format=raw,readonly=on,file={code}",
        "-drive", f"if=pflash,format=raw,file={variables}",
        "-drive", f"if=virtio,format=qcow2,file={disk}",
        "-drive", f"if=none,id=cd,media=cdrom,readonly=on,format=raw,file={iso}",
        "-device", "virtio-scsi-pci",
        "-device", "scsi-cd,drive=cd,bootindex=0",
        "-nic", "user,model=virtio-net-pci",
        "-device", "virtio-vga",
        "-display", "none",
        "-monitor", "none",
        "-serial", "null",
        "-qmp", f"unix:{smoke.QMP_SOCKET},server=on,wait=off",
    ])

    failed = []
    last = None
    try:
        time.sleep(5)
        # Skip the boot menu's one-minute countdown.
        smoke.press("ret")
        for number in range(1, SHOTS + 1):
            time.sleep(INTERVAL)
            if vm.poll() is not None:
                failed.append(f"the virtual machine stopped by itself (exit {vm.returncode})")
                break
            last = os.path.join(outdir, f"installer-{number:02d}.png")
            if not smoke.screenshot(last):
                failed.append(f"could not take screenshot {number}")
                last = None
        if last and is_blank(last):
            failed.append("the screen is still blank after the wait")
    finally:
        if vm.poll() is None:
            vm.kill()
            vm.wait()
        shutil.rmtree(workdir, ignore_errors=True)

    for problem in failed:
        print(f"FAIL: {problem}", flush=True)
    if failed:
        sys.exit(1)
    print(f"PASS: installer started; screenshots are in {outdir}", flush=True)


if __name__ == "__main__":
    main()
