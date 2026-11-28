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
