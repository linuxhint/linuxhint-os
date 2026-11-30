# Progress

Last updated: 2026-11-29

## Where we are

| Phase | State | Pull request |
|---|---|---|
| 1. Skeleton that boots | Done. Boots in CI on x86_64. Not yet booted on aarch64 (your UTM test). | #1 |
| 2. CI boot test, retention | Done | #2 |
| 3. Unbreakable: background updates, health checks, automatic rollback, signed images only | Done and proven in CI on every build | #3 |
| 4. The LinuxHint desktop: layouts, welcome, Updates app, `lh`, drivers, branding | Done in CI. Needs your eyes on a real screen. | #4 |
| 5. Installer ISOs and release v0.1 | Live ISO with the modern installer builds for both architectures. CI installs from it on x86_64 and starts the installed system. Release not cut. | part of #4 |

The pull requests are stacked: merge #1, then #2, #3, #4 in that order. #3 shows a red check from a test-script timeout that is fixed in #4; the image itself was fine.

## What CI proves on every build (x86_64, in a real VM)

- Boots to the login screen, desktop session starts
- 20+ system checks: branding, read-only system, Flathub, printing, drivers, health check, update timer, signature enforcement, `lh`
- Desktop tour with screenshots: welcome pages, start menu, Updates app, Files, App Store, switch to the dock layout and dark colours and back
- Forced-failure test: a deliberately broken update is installed, fails three boots, and the system returns to the working version by itself
- The image is signed, the signature is checked the same way an installed system checks it, and a wrong key is refused, before any public tag moves

When a live ISO is built (x86_64): CI starts it, clicks through the installer, installs to an empty disk, shuts down, and starts the installed disk, which reaches "Welcome to LinuxHint OS". Screenshots of every step are kept with the build.

## What nobody has tested yet

- Booting on aarch64 (Apple Silicon in UTM) and on real hardware
- The live ISO on aarch64 (built, never started) and on real hardware
- Creating the account in the first-start wizard after an install, and everything after it
- A real printer or scanner
- Windows programs through Bottles (x86_64 only)
- Suspend and resume, Wi-Fi, Bluetooth, multiple monitors
- Updating an installed system from one published version to the next over the network (the rollback test uses a locally built update)

## What you need to do

1. **Test in UTM** (aarch64): `just ci-download`, then `docs/TESTING.md` sections 2 to 4. This is the first boot on your Mac's architecture.
2. **Test the live ISO**: in UTM (`docs/TESTING.md` section 8) and on the AMD PC when convenient (section 7).
3. **Decide about H.264 video.** The image does not include the H.264 codec because shipping it ourselves has licensing implications. Today: install VLC from the App Store (the "Everyday" choice in Welcome does it). See `docs/DECISIONS.md`.
4. **Back up `cosign.key`** somewhere safe. If it is lost, installed systems cannot verify new images.
5. **Merge the pull requests** in order when you are happy. `stable` images are published from `main`.
6. Free disk space on the Mac if you can: about 13 GB is left.

## Known issues

- The Updates window shows a question-mark icon and the App Store window title still says "Discover". Cosmetic.
- Switching only the colours to dark keeps the light wallpaper until the layout is switched too.
- The glowing boot splash was tested in an emulator and its files are checked at build time, but CI cannot photograph it (the test VM boots in text mode). First real look is your UTM boot.
- The live ISO starts on UEFI PCs only. PCs from before about 2012 that only have a classic BIOS need the classic installer ISO or a later fix.
- The installer shows some technical wording that comes from Fedora ("Deploying image: layers needed"), and its links are blue rather than orange.
- The first-boot account wizard now says "Welcome to LinuxHint OS" but still has a plain grey background. It only appears on a PC with no account yet.
- Three "Fedora" themes are still listed in Settings because a Plasma package requires them.
- `mcelog.service` fails in virtual machines. Harmless.
- CI boot-tests x86_64 only; aarch64 is built and linted.
- Old CI images: the weekly clean-up has only been dry-run.

## Next

- Your feedback from a real screen
- Migration tools for people coming from Windows (files, bookmarks), a hardware survey tool, fleet management: see `docs/ROADMAP.md`
