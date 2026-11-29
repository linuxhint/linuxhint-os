#!/usr/bin/env bash
# Build product.img: the LinuxHint OS look and name for the installer.
#
#   installer/make-product-img.sh VERSION OUTPUT
#   installer/make-product-img.sh 45 product.img
#
# The installer on the ISO is made from Fedora's packages, so on its own it
# shows Fedora's logo, colours and name. At start-up it looks for
# images/product.img on the install media and copies the files inside over
# its own. This script makes that file. installer/brand-iso.sh puts it on
# the ISO.
#
# Needs ImageMagick, cpio and gzip.
set -euo pipefail

version="${1:?usage: make-product-img.sh VERSION OUTPUT}"
output="${2:?usage: make-product-img.sh VERSION OUTPUT}"

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
brand="${here}/../system_files/usr/share/linuxhint/branding"
tree="$(mktemp -d)"
trap 'rm -rf "${tree}"' EXIT

if command -v magick >/dev/null; then
    im=(magick)
else
    im=(convert)
fi

pixmaps="${tree}/usr/share/anaconda/pixmaps"
mkdir -p "${pixmaps}" "${tree}/run/install/product" "${tree}/usr/lib"

# Logo for the dark left column of the main screen.
"${im[@]}" "${brand}/linuxhint-logo-full-white.png" -resize 150x "${pixmaps}/linuxhint-sidebar-logo.png"

# The same picture under the names Fedora's files use, so nothing can fall
# back to Fedora's art, and plain dark tiles for its two backgrounds.
cp "${pixmaps}/linuxhint-sidebar-logo.png" "${pixmaps}/sidebar-logo.png"
"${im[@]}" -size 8x8 xc:'#14171C' "${pixmaps}/sidebar-bg.png"
"${im[@]}" -size 8x8 xc:'#14171C' "${pixmaps}/topbar-bg.png"
"${im[@]}" "${brand}/linuxhint-logo-full.png" -resize x60 "${pixmaps}/anaconda_header.png"

# The stylesheet, in the two places the installer reads one from: the file
# its Fedora settings point at, and the product folder, which wins over
# everything else.
cp "${here}/linuxhint.css" "${pixmaps}/fedora.css"
cp "${here}/linuxhint.css" "${tree}/run/install/product/anaconda-gtk.css"

# Name and version shown on the install screens. ID stays "fedora" on
# purpose: the installer picks its settings (disk layout, boot loader
# folder) by that ID, and they must stay Fedora's. This file only describes
# the installer itself; the installed system has its own os-release.
cat > "${tree}/usr/lib/os-release" <<EOF
NAME="LinuxHint OS"
VERSION="${version}"
RELEASE_TYPE=stable
ID=fedora
VERSION_ID=${version}
PLATFORM_ID="platform:f${version}"
PRETTY_NAME="LinuxHint OS ${version}"
ANSI_COLOR="0;38;2;250;113;0"
LOGO=linuxhint-logo
HOME_URL="https://linuxhint.com/"
EOF

chmod -R u=rwX,go=rX "${tree}"
output="$(cd "$(dirname "${output}")" && pwd)/$(basename "${output}")"
(cd "${tree}" && find . | LC_ALL=C sort | cpio --quiet -o --format=newc -R 0:0 | gzip -9 > "${output}")
echo "Wrote ${output}:"
gzip -dc "${output}" | cpio --quiet -t
