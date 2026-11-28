# Progress

Last updated: 2026-11-28

## Where we are

**Phase 1 (skeleton that boots): in progress.** Code is on branch `phase-1-skeleton`, CI is building it.

## Done

- Phase 0: tools installed with Homebrew (podman, just, skopeo, cosign, shellcheck). `gh` was already logged in as `linuxhint`.
- Public repo created: https://github.com/linuxhint/linuxhint-os
- Base image chosen: `quay.io/fedora/fedora-kinoite:45` (Universal Blue has no aarch64 builds). Details in `docs/DECISIONS.md`.
- Build plan changed to CI-first because this Mac has 8 GB RAM and 16 GB free disk.
- Containerfile with LinuxHint OS branding in `os-release`, plus `bootc container lint`.
- CI: native builds for x86_64 and aarch64, multi-arch tag on GHCR, cosign signing, on-demand aarch64 qcow2.
- cosign keypair generated (`cosign.key` gitignored, `cosign.pub` committed).
- Test user password generated into gitignored `config.local.toml` and stored as the `TEST_USER_PASSWORD` secret.

## What you need to do

1. **Add the signing key secret**. Run this in a terminal in the repo folder:
   ```sh
   gh secret set SIGNING_SECRET --repo linuxhint/linuxhint-os < cosign.key
   ```
   Until this is done, test images (`dev-*`) are published unsigned and a `stable` build will fail on purpose.
2. **Back up `cosign.key`** somewhere safe (password manager). If it is lost, already-installed systems cannot verify new images.
3. **Free some disk space** if you can. 16 GB free is just enough to download and import the test disk; 30 GB would be comfortable.
4. Test milestone 1 when CI is green: `docs/TESTING.md` sections 1 to 3.

## Next

- Phase 2: boot the qcow2 headless in CI (QEMU/KVM) and run smoke tests, tag retention (30 days), ISO workflow for both arches.
- Phase 3: automatic updates, health checks, rollback, signature verification on the installed system.

## Assets needed from you (for Phase 4, not urgent)

- Logo as SVG (square mark, plus a horizontal version with the name if you have one)
- Wallpapers: 3840x2160 PNG or JPG, one light and one dark
- Brand colours (hex) if they are fixed
