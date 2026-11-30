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

## 2026-11-29: Updates and rollback

- **Updates:** bootc's own timer (`bootc-fetch-apply-updates.timer`), with a drop-in that runs `bootc upgrade` without `--apply`. Upstream's default restarts the machine after downloading, which is fine for servers and unacceptable on a desktop. The update is staged and used at the next restart.
- **Health checks:** greenboot 0.16 (the Rust version made for bootc). On the restart after an update it gives the new version three boot attempts. If the required checks fail each time, the bootloader goes back to the previous version.
- **We do not ship greenboot's default checks.** One of them fails the boot when DNS is unreachable. A laptop with no Wi-Fi would roll back a perfectly good update. Our required check is local only: the login screen service must come up and stay up. Network is a "wanted" check, which is logged but never causes a rollback.
- **Signature checking is not enforced yet.** It needs signed images, which needs the `SIGNING_SECRET` secret. Enforcing it before that would stop test systems from updating.

## 2026-11-29: Target user changed to people and small organisations leaving Windows

- Talha's decision. The business idea is paid migrations plus a per-PC monthly fee, with the OS free. The original brief's audience (DevOps learners) becomes secondary.
- Technical base is unchanged: Fedora Kinoite, KDE, bootc. "Unbreakable" and "familiar" matter even more for office users.
- Phase 4 priorities shift toward the Windows-style layout, default office apps, the welcome flow and a guided Windows-app installer built on Wine/Bottles, with `lh` as an extra.
- Windows apps are x86 programs, so that feature has to be tested on the x86_64 AMD PC, not the Apple Silicon Mac.

## 2026-11-29: Old hardware is a requirement

- Talha's requirement: support as much old hardware as possible, especially printers and scanners. Offices keep peripherals for a decade, and "my printer stopped working" ends a migration.
- Plan for Phase 4 (not built yet):
  - **Printers:** keep driverless printing (IPP Everywhere / AirPrint, covers most printers made since about 2010) and add the classic driver packs for older models: Gutenprint, HPLIP (HP), foomatic and its database, SpliX (Samsung/Xerox lasers), brlaser (Brother lasers), Epson ESC/P-R, ptouch (label printers), plus `ipp-usb` for USB printers that speak IPP.
  - **Scanners:** SANE backends, `sane-airscan` for driverless network and USB scanners, HPLIP for HP all-in-ones, and a simple scanning app.
  - **PCs:** all firmware packages, both Wi-Fi back ends, and a check that the desktop is usable on 4 GB RAM.
  - A `docs/HARDWARE.md` list of what was really tested, and a place for users to report models.
- Known limits, to be honest with customers about:
  - Fedora needs a 64-bit x86 CPU (x86_64). 32-bit-only PCs (roughly before 2007) cannot run it.
  - A few printers and scanners only have a closed Windows driver from the maker (some Canon and cheap "GDI" models). Nothing open can drive those; the migration survey must flag them before the switch.
  - Very old NVIDIA graphics cards only get the basic open driver.
- Package names above are from memory and must be checked against Fedora 45 when the work starts.

## 2026-11-29: Phase 4 choices

- **`lh` is one Bash script** with a stub-based test suite. No build toolchain, easy to audit, runs on both architectures.
- **Welcome uses Plasma's own Welcome app** with our greeting and four pages, started once per user with only those pages. No separate GUI toolkit in the image.
- **The Updates app is a small dialog tool** (kdialog). The Qt QML runtime that a richer app would need is only in a development package that pulls in about 440 MB.
- **Layouts are global themes**: `org.linuxhint.desktop`, `.dark`, `.mac`, `.macdark`. One command or one click switches.
- **App names are plain**: Files, App Store, Settings, Terminal, Text Editor, Document Viewer, Image Viewer, Task Manager.
- **LibreOffice and the viewers are in the image** (not Flatpaks) so a fresh install is useful offline.
- **Flathub is the only app source.** Preconfigured through `/etc/flatpak/remotes.d` plus a boot service that removes the filter and switches Fedora's Flatpak remotes off.
- **Codecs:** Fedora's builds play open formats, MP3 and AAC, but not H.264/H.265. We do not ship Cisco's OpenH264 in the image or add RPM Fusion: both raise distribution questions for a commercial product. VLC from Flathub carries its own codecs. Needs the founder's decision before v1.0.
- **Initramfs is rebuilt in the image** (same dracut call Universal Blue uses) so the boot splash and our system identity are present from the first moment. The build compares the module list with the stock initramfs and fails if anything is missing.
- **Boot splash:** our own Plymouth theme, the logo on a dark background with the bulb softly glowing. Same animation between login and desktop.
- **Installer ISO:** `anaconda-iso` with Fedora's repositories passed by `--force-repo`. The builder no longer falls back to Fedora's repositories for a renamed system.
- **Old hardware:** classic printer and scanner drivers are in the image (see `build_files/40-hardware.sh`).

## 2026-11-29: Video codecs: VLC from the App Store

- Founder's decision: fine. H.264/H.265 playback comes from the VLC Flatpak (installed by the "Everyday" choice in Welcome); no codec packages are added to the image.

## 2026-11-29: First-boot wizard

- Plasma's account wizard is kept for PCs that arrive without an account. It is skipped when an account already exists (installer or prepared disk), so nobody is asked to create a second one.
- This Plasma version hard-codes "Welcome to Plasma Desktop". The build replaces the product name in the wizard's compiled text and gives it our background. Newer Plasma drops the line, and the build step then does nothing.

## 2026-11-30: Live ISO with the modern installer

- The first ISO used the builder's `anaconda-iso` type. Its installer is Fedora's old one: dated screens, Fedora's logo, and upstream now calls that type legacy.
- The ISO people download is now a live system (`live/`): the real desktop starts from the stick and opens Fedora's current installer, a four-step wizard, with our name, logo and colours. The image to install is stored inside the ISO, so installing works offline.
- The layout follows Aurora's ISO, which is also built on Kinoite, and uses the same small ISO builder (Titanoboa, pinned to a commit).
- The installer does not ask for an account. The first-start wizard on the installed PC does, which also suits PCs we prepare for someone else.
- A PC installed from an ISO follows the tag the ISO was built from: `stable` for release ISOs, the test tag for test ISOs.
- The classic ISO is kept as a fallback and got our logo and name through a `product.img` overlay (`installer/`).
- Limits: the live ISO needs UEFI and about 4 GB of memory. BIOS-only PCs are on the roadmap.

## 2026-11-30: A look of our own

- Feedback from the first real install: the desktop looked old and still looked like Fedora and stock KDE.
- New default look: dune wallpapers (morning for light, evening for dark), our own light and dark colour schemes, Inter and JetBrains Mono, Papirus icons with orange folders, and one floating bar at the bottom with the start menu and apps in the middle.
- Only packages from Fedora's own repositories are used (Papirus, Inter, JetBrains Mono). Third-party window styles (Klassy, Darkly, Kvantum themes) were left out: they are not in Fedora, and a style that breaks after an update is the opposite of what this OS promises.
- Light stays the default; dark is one click in Welcome and brings its own wallpaper.
