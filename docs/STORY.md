# Story notes (for the "I built my own Linux distro" video)

## Phase 0

- First surprise: the plan said "build locally on the Mac", but the Mac has 8 GB RAM and 16 GB free disk. An OS image build plus a disk image wants about 40 GB. So the whole build moved to GitHub Actions, which gives free native x86_64 **and** arm64 runners for public repos. The laptop only downloads the finished disk.
- Second surprise: the preferred base (Universal Blue) does not publish aarch64 images at all. One command shows it:
  ```sh
  skopeo inspect --raw docker://ghcr.io/ublue-os/kinoite-main:45   # single manifest, amd64
  skopeo inspect --raw docker://quay.io/fedora/fedora-kinoite:45   # manifest list: amd64 + arm64
  ```
  So the base is official Fedora Kinoite 45.
- The entire OS is one `Containerfile`. Renaming a distro is a `sed` on `/usr/lib/os-release`.

## Phase 1

- The OS image built and passed `bootc container lint` on both arches on the first CI run. The disk image did not.
- `bootc-image-builder` died three times with `mount: /run/osbuild/containers/storage: permission denied`, as root, in a `--privileged` container. Things that did not fix it: resetting podman storage (the documented workaround for bootc-image-builder issue 446), and `--security-opt apparmor=unconfined`.
- What found it: dumping the kernel log after the failure.
  ```sh
  sudo dmesg | grep -i apparmor
  # apparmor="DENIED" operation="capable" profile="unpriv_bwrap" comm="mount" capname="sys_admin"
  ```
  Ubuntu 26.04 ships an AppArmor profile that attaches to any `/usr/bin/bwrap` by path, even one inside a privileged container. osbuild uses bwrap for its build sandbox, so root quietly lost mount and chown. Fix: unload that one profile on the throwaway CI VM (`apparmor_parser -R /etc/apparmor.d/bwrap-userns-restrict`).

## Phase 2

- CI now proves the OS boots before publishing it: build a qcow2, start it in QEMU/KVM on the runner, log in over the serial console with a Python `pexpect` script, and run checks (`bootc status`, read-only `/usr`, Flatpak, network). 9 of 9 passed on the first try.
  ```sh
  sudo SMOKE_PASSWORD=... python3 tests/smoke.py output/qcow2/disk.qcow2
  ```
- Trick for checking a command's result over a dumb serial line: send `cmd; echo "LH-RC=$?=END"` and wait for `LH-RC=<number>=END`. The echoed command line contains `$?`, not a number, so only the real result matches.
- Renaming the OS had a price: the ISO builder refused with `requested repository not found: for distribution "linuxhint-45"`. The qcow2 builder respects `ID_LIKE=fedora`; the ISO builder wants repos for our exact ID. Parked for Phase 5.
- Gotcha: the disk builder prints its whole manifest to the log, including the test user's password hash. Public repo, public logs. Now filtered with `sed`.
- Registry clean-up is not just "delete old tags": a multi-arch tag is a list pointing at per-arch images. Delete a per-arch image that an old `stable-DATE` list still points to and that rollback target is broken. `ci/prune.py` walks the lists first.

## Phase 3

- "Unbreakable" in three small pieces: a one-line systemd drop-in so updates never restart the computer, the `greenboot` package, and one health-check script (is the login screen up?).
- Did not ship greenboot's stock checks: one fails the boot if DNS does not resolve. Laptop, no Wi-Fi, fresh update: rollback for no reason.
- The test worth filming: break the OS on purpose and watch it heal. Inside the VM, build "the same OS plus a health check that always exits 1", switch to it, reboot.
  ```sh
  sudo bootc image copy-to-storage
  sudo podman build -t localhost/lh-broken -f Containerfile.broken .
  sudo bootc switch --transport containers-storage localhost/lh-broken
  sudo systemctl reboot
  ```
  CI log: login prompt #2, #3, #4 (three failed attempts), then #5 stays up on the original image, with `lh-broken` listed as the rollback entry. Worked on the first run.

## Phase 4 and 5

- Screenshots from CI: the boot test logs the test user in, then drives the VM's keyboard and takes pictures through the QEMU monitor (`screendump`, `send-key`). That is how the desktop was reviewed without a screen attached.
- Real bugs only a real boot found:
  - `lh doctor` said the disk was 0% free. On an image-based system `/` is a read-only image; the real disk is at `/sysroot`.
  - The Flathub setup service raced the network on one boot out of two.
  - Removing Fedora's welcome package silently deleted our greeting file, because that package owned the same path.
  - Signature enforcement: the update source lives on a read-only mount, and bootc only enforces when the policy default is "reject".
- The ISO builder refused `linuxhint-45`. Root cause in the builder's source: since v89 the ISO path looks up package repositories only by exact OS ID. Fix: two `--force-repo` flags.
- Glowing logo at boot: Plymouth `script` theme, two sprites (halo and lit bulb) whose opacity breathes over five seconds. Needs the initramfs rebuilt in the image, the riskiest single step in the build.
