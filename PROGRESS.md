# Progress

Last updated: 2026-11-29

## Where we are

- **Phase 1 (skeleton that boots): waiting for your UTM test.** PR #1.
- **Phase 2 (CI): done, PR #2** (stacked on PR #1). CI now boots every build in a real VM and runs smoke tests before anything is published. The first run passed all 9 checks on x86_64, so we know the image boots to the graphical login. The aarch64 image is built the same way but only you can boot-test it (UTM).

## Done

- Phase 0: tools installed with Homebrew (podman, just, skopeo, cosign, shellcheck). `gh` was already logged in as `linuxhint`.
- Public repo created: https://github.com/linuxhint/linuxhint-os
- Base image chosen: `quay.io/fedora/fedora-kinoite:45` (Universal Blue has no aarch64 builds). Details in `docs/DECISIONS.md`.
- Build plan changed to CI-first because this Mac has 8 GB RAM and 16 GB free disk.
- Containerfile with LinuxHint OS branding in `os-release`, plus `bootc container lint`.
- CI: native builds for x86_64 and aarch64, multi-arch tag on GHCR, cosign signing, on-demand aarch64 qcow2.
- cosign keypair generated (`cosign.key` gitignored, `cosign.pub` committed).
- Boot test gate: amd64 qcow2 booted in QEMU/KVM, checks run over the serial console (`tests/smoke.py`). Publishing waits for it.
- Registry clean-up job (`ci/prune.py`, weekly): keeps `stable` images for 90 days as rollback targets, removes leftovers. Dry run tested.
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

- **Installer ISO does not build yet.** The ISO builder looks for package repositories named after the OS ID and finds none for `linuxhint-45` (the qcow2 path falls back to Fedora, the ISO path does not). Planned for Phase 5; qcow2 is unaffected.
- The VM's hostname shows as `fedora`, not `linuxhint`. Cosmetic, to fix with the branding work in Phase 4.
- The Phase 1 CI logs (public) contain the salted hash of the test VM password, printed by the disk builder. It is a random 14-character password for a throwaway VM, so not practically crackable, and new runs hide it. Say the word if you want those old logs deleted or the password rotated.

- The Fedora logo name is still referenced in `os-release` until our logo exists (Phase 4).

## Next

- Phase 3: automatic updates, health checks, rollback, signature verification on the installed system.

## Assets needed from you (for Phase 4, not urgent)

- Logo as SVG (square mark, plus a horizontal version with the name if you have one)
- Wallpapers: 3840x2160 PNG or JPG, one light and one dark
- Brand colours (hex) if they are fixed
