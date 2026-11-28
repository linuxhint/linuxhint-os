# Roadmap

## v0.1 (in progress)

1. Skeleton that boots (Phase 1)
2. CI smoke test in QEMU, tag retention (Phase 2)
3. Auto updates, health checks, automatic rollback, signature verification (Phase 3)
4. `lh` CLI, Flathub / Homebrew / Distrobox, welcome flow, branding, terminal tweaks (Phase 4)
5. Installer ISOs for both arches, release notes (Phase 5)

## Later ideas

- Smaller updates: rechunk the image (chunkah or `rpm-ostree compose build-chunked-oci`) and push with zstd:chunked
- Media codecs and hardware extras that Universal Blue images include by default
- CI for pull requests from forks (today CI runs on pushes to `main` and `phase-*` only)
- NVIDIA variant, gaming tweaks
- Server edition
- Real `lh lab` content
- Debian edition once bootc on Debian is production ready (keep `lh` and branding distro-neutral)
- Keyless (OIDC) cosign signing alongside the key
