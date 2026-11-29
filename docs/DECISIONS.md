# Decisions

Short log of choices made and why. Newest at the bottom.

## 2026-11-28: Base image is `quay.io/fedora/fedora-kinoite:45`

- Fedora 45 is the current stable release (checked `fedoraproject.org/releases.json`: 43, 44, 45 are listed as released).
- Checked real multi-arch support with `skopeo inspect --raw`:

  | Image | Arches published |
  |---|---|
  | `ghcr.io/ublue-os/kinoite-main:45` | x86_64 only (single manifest) |
  | `ghcr.io/ublue-os/base-main:45` | x86_64 only |
  | `quay.io/fedora/fedora-kinoite:45` | x86_64 + aarch64 |
  | `quay.io/fedora/fedora-bootc:45` | x86_64 + aarch64 (+ ppc64le, s390x) |

- Universal Blue was the first preference but has no aarch64 build, which rules it out because the first test machine is an Apple Silicon Mac. Official Fedora Kinoite is option 2 in the brief and gives KDE Plasma 6 on Wayland on both arches with no extra work.
- Cost of not using Universal Blue: we do not get their extras for free (media codecs from RPM Fusion, udev rules, `ujust`). We add the ones we need ourselves in Phase 4.
- KDE stays. No reason found to prefer GNOME.

## 2026-11-28: CI-first builds instead of local builds

- The Mac has 8 GB RAM and about 16 GB free disk. A local image build plus qcow2 needs roughly 40 GB and a VM with 8 GB RAM, so the brief's local loop cannot run here. Talha chose CI-first.
- GitHub Actions builds the image on native runners for both arches and builds the aarch64 qcow2. The Mac only downloads the finished disk and runs it in UTM.
- Effect on the plan: the publishing and signing parts of Phase 2 moved into Phase 1, because the disk builder pulls the image from the registry. Phase 2 is now the QEMU smoke test, tag retention and the ISO workflow polish.
- The `just build`, `just qcow2` and `just iso` recipes still exist for a bigger machine later (the AMD PC).
- No podman machine was created yet. It will be a small one (2 CPU, 3 GB) when Phase 4 needs quick container tests of `lh`.

## 2026-11-28: Runners are `ubuntu-26.04` and `ubuntu-26.04-arm`

- The brief suggested `ubuntu-24.04` / `ubuntu-24.04-arm`. Both still exist, but the 26.04 labels are current and ship a newer podman, which matters for bootc builds. Both are native, no QEMU emulation.

## 2026-11-28: Repo and registry

- Repo: `linuxhint/linuxhint-os`, public. Free Actions minutes on both arches, free GHCR storage, anonymous image pulls.
- Image: `ghcr.io/linuxhint/linuxhint-os`. `stable` comes from `main`; `dev-<branch>` comes from `phase-*` branches so a phase can be boot-tested before its PR is merged.
- Commits use the GitHub no-reply address so no private email lands in a public repo.

## 2026-11-28: Signing

- cosign keypair generated locally with an empty password. `cosign.key` is gitignored and stored as the `SIGNING_SECRET` Actions secret; `cosign.pub` is committed.
- The publish job fails if the secret is missing, so an unsigned image can never be tagged `stable` silently.
- Verification on the installed system (the `policy.json` side) is Phase 3.

## 2026-11-28: Test user for qcow2 images

- qcow2 images need a pre-made user (there is no installer step). Name `linuxhint`, password random, stored only in the gitignored `config.local.toml` and the `TEST_USER_PASSWORD` Actions secret. CI appends it to the builder config at run time.

## 2026-11-28: OS identity

- `ID=linuxhint` with `ID_LIKE=fedora`. Tools that look for Fedora (dnf, bootc-image-builder, Distrobox, Homebrew) fall back to `ID_LIKE`.
- `VERSION_ID` stays the Fedora number (45) because package tooling reads it.
- The Fedora logo reference in `os-release` (`LOGO=`) is still present until our own logo exists (Phase 4, needs the logo SVG from Talha).

## 2026-11-29: Boot test over the serial console

- CI builds an amd64 qcow2 from the just-built image, boots it in QEMU/KVM and runs `tests/smoke.py`. The multi-arch tag is only published if it passes.
- The test logs in over the serial console instead of SSH. Reason: a desktop OS should not ship with an SSH server enabled, and the serial route needs nothing in the image. Only the CI test disk gets `console=ttyS0` and a throwaway random password.
- Only x86_64 is boot-tested in CI (KVM is available on those runners). aarch64 is built and linted but boot-tested by hand in UTM.

## 2026-11-29: Image retention

- `stable-YYYYMMDD` tags are kept 90 days (the brief asks for at least 30) so rollback and pinning targets exist. `dev-*` test images are kept 14 days. Per-arch images and signatures are kept for as long as a kept tag points at them.

## 2026-11-29: Installer ISO deferred to Phase 5

- `anaconda-iso` fails with `requested repository not found: for distribution "linuxhint-45"`. Options to evaluate in Phase 5: give the builder a repository definition for our ID, try the `bootc-installer` ISO type, or build the ISO from an image variant that keeps `ID=fedora`.
