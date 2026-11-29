# Progress

Last updated: 2026-11-29

## Where we are

**Phase 1 (skeleton that boots): ready for you to test.** Code is on branch `phase-1-skeleton` with an open PR. CI is green: the image builds and passes `bootc container lint` on x86_64 and aarch64, and an aarch64 qcow2 test disk (about 4 GB) is waiting as a CI artifact. Nobody has booted it yet. That is your test.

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
4. **Test milestone 1:** run `just ci-download`, then follow `docs/TESTING.md` sections 2 and 3. The CI artifact expires 7 days after it was built (rebuild with a commit message containing `[qcow2]`, or `just ci-qcow2` once the PR is merged).
5. If it boots, merge the PR. Merging will fail the `stable` publish until step 1 is done.

## Known issues

- The disk builder prints `customizations.filesystem: not supported` and seems to ignore the 20 GiB minimum root size in `disk_config/qcow2.toml`, so the test disk may have a small root filesystem (fine for a boot test, tight for installing many apps). To fix in Phase 2.
- The Fedora logo name is still referenced in `os-release` until our logo exists (Phase 4).

## Next

- Phase 2: boot the qcow2 headless in CI (QEMU/KVM) and run smoke tests, tag retention (30 days), ISO workflow for both arches.
- Phase 3: automatic updates, health checks, rollback, signature verification on the installed system.

## Assets needed from you (for Phase 4, not urgent)

- Logo as SVG (square mark, plus a horizontal version with the name if you have one)
- Wallpapers: 3840x2160 PNG or JPG, one light and one dark
- Brand colours (hex) if they are fixed
