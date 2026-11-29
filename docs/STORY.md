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
