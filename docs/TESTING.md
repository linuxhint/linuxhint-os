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

## 5. Desktop checklist (Phase 4)

- [ ] Start-up shows the LinuxHint logo with the glowing bulb, not text
- [ ] First boot offers to create your account
- [ ] Welcome opens once: greeting, Choose your layout, What will you use this computer for, Coming from Windows, Updates and safety
- [ ] Choosing "Mac-style" moves the bar to the top and shows a dock; "Windows-style" puts it back
- [ ] Start menu opens with the Windows key; Files, App Store, Settings and Terminal are named in plain words
- [ ] App Store installs an app (try Spotify)
- [ ] A PDF opens in Document Viewer, a photo in Image Viewer, a .docx in LibreOffice
- [ ] Print Screen takes a screenshot; Windows+E opens Files; Ctrl+Shift+Esc opens Task Manager
- [ ] Updates app shows the version and "Your computer is up to date"
- [ ] In Terminal: `lh status`, `lh doctor`, `lh install vlc`, `lh box ubuntu`
- [ ] A printer is found in Settings > Printers (real hardware)

## 6. The "non-Linux friend" test

Sit someone who has never used Linux in front of it. Say only what is in quotes. Do not help. Write down every place they hesitate for more than a few seconds: each one is a bug to report.

1. "Connect to the Wi-Fi."
2. "Install Spotify." (or VS Code)
3. "Open this PDF." (put one on a USB stick first)
4. "Take a screenshot and find the picture."
5. "Copy a file from the USB stick to Documents."
6. "Change the wallpaper."
7. "Check that the computer is up to date."
8. "Make the desktop look like a Mac." (they should find Welcome or Settings)

## 7. Install from the live ISO on a PC (x86_64)

The live ISO starts the LinuxHint OS desktop from the USB stick without touching the PC, and opens "Install LinuxHint OS". Installing needs no internet.

1. Get the ISO: on GitHub open the repo, Actions, "Build live ISO", Run workflow with tag `stable` (or a `dev-...` tag) and arch `amd64`. Download the artifact when it finishes (about 4.5 GB) and unzip it.
2. Write it to a USB stick of 8 GB or more. On the Mac: `diskutil list` to find the stick (for example `/dev/disk4`), then
   ```sh
   diskutil unmountDisk /dev/disk4
   sudo dd if=linuxhint-os-live-stable-x86_64.iso of=/dev/rdisk4 bs=4m status=progress
   ```
   Triple-check the disk number: `dd` erases whatever it points at. balenaEtcher does the same with a window if you prefer.
3. Boot the PC from the stick (usually F12, F10 or Esc at power-on). The PC must start in UEFI mode; very old BIOS-only PCs cannot start this ISO yet.
4. The installer opens by itself: language, disk ("Use entire disk"), optional encryption, review, "Erase data and install". About 10 to 20 minutes.
5. Press Reboot and remove the stick. The PC starts with "Welcome to LinuxHint OS": create your account there.
6. Afterwards `sudo bootc status` should show the tag the ISO was built from, and `lh doctor` should be all PASS.

The installer erases the disk you choose. Use a spare PC or a spare disk.

## 8. The live ISO in UTM (Apple Silicon)

1. In UTM: **+**, **Virtualize**, **Linux**. Leave "Use Apple Virtualization" unticked. Under **Boot ISO Image** pick the `aarch64` live ISO.
2. Memory **6144 MB** if the Mac can spare it (4096 MB is the minimum: the live system runs from memory), 4 CPU cores, a 40 GB disk.
3. In the VM's settings choose display **virtio-gpu-pci** and keep **UEFI Boot** ticked.
4. Start it, pick "Try or Install LinuxHint OS", and follow steps 4 and 5 above. Before the restart, clear the ISO from the VM's CD drive so it starts from the disk.

## 9. The classic installer ISO

"Build disk image" with type `anaconda-iso` still builds the older, plainer installer (no live desktop, smaller memory needs). It carries the LinuxHint OS logo and name too. Use it only where the live ISO does not start.
