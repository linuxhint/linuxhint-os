# Testing LinuxHint OS

## 1. Get the test disk (aarch64 qcow2)

CI builds it. From the repo folder:

```sh
just ci-download        # downloads the newest qcow2 into output/
```

To build a fresh one from the branch you are on: `just ci-qcow2`, wait about 30 minutes (`just ci-watch`), then `just ci-download`.

Disk space: the qcow2 is several GB and UTM makes its own copy when importing. Have at least 15 GB free, and delete `output/` right after importing (`just clean`).

## 2. Run it in UTM (Apple Silicon, UTM 5)

1. Open UTM, click **+** (Create a New Virtual Machine).
2. Choose **Virtualize**, then **Linux**.
3. Leave the boot ISO empty and leave "Apple Virtualization" **unticked** (we want QEMU). Continue.
4. Memory **4096 MB**, CPU cores **4**. Continue. (This Mac has 8 GB, so close heavy apps first. 3072 MB works if it is tight.)
5. Storage: accept the default, it gets replaced in step 8. Continue.
6. Shared directory: skip. Continue.
7. Name it `LinuxHint OS`, tick **Open VM Settings**, then Save.
8. In settings, under **Drives**: delete the existing drive(s). Click **New**, then **Import**, pick `output/.../linuxhint-os-*-aarch64.qcow2`. Interface: **VirtIO**.
9. Under **Display**: Emulated Display Card **virtio-gpu-pci**. (If the desktop is sluggish try `virtio-gpu-gl-pci`; if the screen stays black, go back to `virtio-gpu-pci`.)
10. Under **QEMU**: **UEFI Boot** ticked.
11. Save and press play.

Log in as user `linuxhint`. The password is in `config.local.toml` in the repo folder.

These steps were written from UTM 5 documentation and not yet clicked through on this machine. If a step does not match what you see, that is a docs bug: tell me which step.

## 3. Milestone 1 checklist

- [ ] VM boots to the login screen without dropping to a text prompt
- [ ] Login works and the Plasma desktop appears
- [ ] In a terminal (Konsole): `cat /etc/os-release` shows `NAME="LinuxHint OS"` and `ID=linuxhint`
- [ ] `sudo bootc status` shows the image `ghcr.io/linuxhint/linuxhint-os:...`
- [ ] Network works (open the browser)

## 4. Full test checklist (filled in as phases land)

- [ ] Boot and login
- [ ] Wi-Fi / network
- [ ] Flatpak install from the App Store (Phase 4)
- [ ] `lh` commands (Phase 4)
- [ ] Update to a newer image, then restart (Phase 3)
- [ ] Forced-failure rollback test (Phase 3)
- [ ] Suspend / resume (real hardware only)

## 4a. Forced-failure rollback test (Phase 3)

CI runs this on every build (job "Boot test (QEMU)", lines starting `rollback:`). To see it yourself in a VM, in a terminal:

```sh
# 1. Make a broken update: the same OS plus a health check that always fails
sudo bootc image copy-to-storage
cat > /tmp/Containerfile.broken <<'EOT'
FROM localhost/bootc
RUN mkdir -p /etc/greenboot/check/required.d && printf '#!/bin/bash\nexit 1\n' > /etc/greenboot/check/required.d/00-forced-failure.sh && chmod 0755 /etc/greenboot/check/required.d/00-forced-failure.sh
EOT
sudo podman build -t localhost/lh-broken -f /tmp/Containerfile.broken /tmp

# 2. Switch to it and restart
sudo bootc switch --transport containers-storage localhost/lh-broken
sudo systemctl reboot
```

Expected: the VM restarts by itself three more times, then stays up. Log in and run `sudo bootc status`. "Booted" is the original image and `localhost/lh-broken` is listed under "rollback". The copy needs about 10 GB free inside the VM.

## 5. The "non-Linux friend" test (Phase 4)

To be written with the welcome flow: connect to Wi-Fi, install Spotify or VS Code, open a PDF, take a screenshot, copy a file from a USB drive, change the wallpaper, update the system. Anything they get stuck on is a bug.

## 6. x86_64 ISO to USB for the AMD PC (Phase 5)

To be written when the ISO workflow is tested.
