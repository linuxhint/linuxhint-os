# Roadmap

## v0.1 (now)

Unbreakable base, familiar desktop, welcome flow, Updates app, `lh`, old-hardware drivers, installer ISOs. See `PROGRESS.md`.

## v0.2: moving in from Windows

- Guided Windows-program installer on top of Bottles (double-click an `.exe`, tested app profiles, honest "this one needs real Windows" messages). x86_64 only.
- Migration helper: copy documents, pictures and browser bookmarks from a Windows disk or backup
- Hardware survey tool to run on the old Windows PC before switching (flags printers and devices that will not work)
- `docs/HARDWARE.md`: a list of printers, scanners and PCs that were really tested
- Own colour schemes so highlights are LinuxHint orange from the first login
- Branded background for the first-boot account wizard
- Live ISO that also starts on BIOS-only PCs (pre-2012)
- Windows detection in the installer: warn about BitLocker, offer to keep Windows alongside
- A richer Updates app
- Translations

## Later

- Fleet management for offices: one dashboard for updates, apps and settings on many PCs
- Office server edition on a long-life base (CentOS Stream or AlmaLinux with the same bootc tooling): files, logins, backups
- Smaller updates (rechunked images, zstd:chunked)
- NVIDIA variant, gaming extras
- Real `lh lab` content
- aarch64 boot test in CI, tests for pull requests from forks
- Keyless signing alongside the key
- Debian or Ubuntu edition once bootc is production ready there
