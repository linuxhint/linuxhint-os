#!/usr/bin/env bash
# Put the LinuxHint OS look on an installer ISO, in place.
#
#   installer/brand-iso.sh path/to/installer.iso VERSION
#
# Adds images/product.img (see make-product-img.sh) to the ISO, keeps it
# bootable, and renews the checksum that "Test this media" verifies.
#
# Needs xorriso and implantisomd5 (package isomd5sum), plus what
# make-product-img.sh needs.
set -euo pipefail

iso="${1:?usage: brand-iso.sh ISO VERSION}"
version="${2:?usage: brand-iso.sh ISO VERSION}"

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "${work}"' EXIT

"${here}/make-product-img.sh" "${version}" "${work}/product.img"

# Write a new ISO next to the old one with the extra file; "replay" keeps
# the boot setup exactly as the builder made it.
new="${iso%.iso}.branded.iso"
rm -f "${new}"
xorriso -indev "${iso}" -outdev "${new}" \
    -boot_image any replay \
    -map "${work}/product.img" /images/product.img
mv "${new}" "${iso}"

implantisomd5 --force "${iso}"
checkisomd5 "${iso}"

xorriso -indev "${iso}" -find /images/product.img -exec lsdl -- 2>/dev/null
xorriso -indev "${iso}" -pvd_info 2>/dev/null | grep -i "volume id"
