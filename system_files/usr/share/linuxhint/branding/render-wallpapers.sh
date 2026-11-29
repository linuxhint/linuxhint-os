#!/usr/bin/env bash
# Draw the LinuxHint wallpapers.
#
#   render-wallpapers.sh OUTDIR [WIDTH HEIGHT]
#
# Writes linuxhint-wallpaper-light.jpg, linuxhint-wallpaper-dark.jpg and
# linuxhint-wallpaper-login.jpg into OUTDIR (3840 x 2160 unless told
# otherwise). Needs ImageMagick 7 and, for the login picture, the files
# linuxhint-mark-white.png and glow.png next to this script or in the places
# the image build keeps them.
#
# The image build runs this (build_files/60-desktop.sh), so the big pictures
# never have to be stored in the repository. Run it by hand to look at a
# change:  branding/wallpapers/render-wallpapers.sh /tmp/wp 1920 1080
#
# The look: calm and mostly neutral. Soft paper tones for the light one, deep
# blue-grey for the dark one, each with a quiet warm light in the bottom
# right corner in the orange of the logo, and a few faint rings around it.
# The top left stays plain for desktop icons and the bottom edge stays calm
# for the taskbar. The login picture is the dark one with a small glowing
# mark in the corner the light comes from.
set -euo pipefail

out="${1:?usage: render-wallpapers.sh OUTDIR [WIDTH HEIGHT]}"
W="${2:-3840}"
H="${3:-2160}"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

ORANGE='#FA7100'

command -v magick >/dev/null 2>&1 || {
    echo "render-wallpapers: ImageMagick 7 (magick) is needed" >&2
    exit 1
}

# find_asset NAME DIR...: first DIR that has NAME.
find_asset() {
    local name="$1" dir
    shift
    for dir in "$@"; do
        if [[ -s "${dir}/${name}" ]]; then
            echo "${dir}/${name}"
            return 0
        fi
    done
    echo "render-wallpapers: ${name} not found" >&2
    return 1
}

work="$(mktemp -d)"
trap 'rm -rf "${work}"' EXIT
mkdir -p "${out}"

# The soft shapes are drawn small and enlarged; they have no detail to lose.
w=$((W / 4))
h=$((H / 4))

# blob OUT COLOUR CENTRE-X% CENTRE-Y% RADIUS% STRENGTH
# A round patch of colour that fades out smoothly. Position and radius are
# in percent of the picture width (y in percent of the height).
blob() {
    local file="$1" colour="$2" cx="$3" cy="$4" radius="$5" strength="$6"
    local d x y
    d=$((w * radius * 2 / 100))
    x=$((w * cx / 100 - d / 2))
    y=$((h * cy / 100 - d / 2))
    magick -size "${w}x${h}" xc:black \
        \( -size "${d}x${d}" radial-gradient:white-black -evaluate Pow 1.7 \) \
        -geometry "+${x}+${y}" -compose Over -composite \
        -evaluate Multiply "${strength}" -depth 16 "${work}/blob-alpha.png"
    magick -size "${w}x${h}" "xc:${colour}" "${work}/blob-alpha.png" \
        -alpha off -compose CopyOpacity -composite -depth 16 "${file}"
}

# rings OUT COLOUR
# A few thin, faint rings around the bottom right corner, like light
# spreading from a lamp just outside the picture.
rings() {
    local file="$1" colour="$2" cx cy r args=()
    cx=$((W * 90 / 100))
    cy=$((H * 108 / 100))
    for r in 30 42 55 69 84; do
        args+=(-draw "circle ${cx},${cy} ${cx},$((cy - W * r / 100))")
    done
    magick -size "${W}x${H}" xc:none -fill none -stroke "${colour}" \
        -strokewidth "$((W / 1280))" "${args[@]}" -depth 16 "${file}"
}

# paint NAME TOP-LEFT BOTTOM-RIGHT COOL WARM-STRENGTH RING-COLOUR GRAIN
paint() {
    local name="$1" from="$2" to="$3" cool="$4" warm="$5" ring="$6" grain="$7"
    blob "${work}/cool.png" "${cool}" 22 24 62 0.85
    blob "${work}/warm.png" "${ORANGE}" 90 104 46 "${warm}"
    rings "${work}/rings.png" "${ring}"
    magick -size "${w}x${h}" -define gradient:angle=135 "gradient:${from}-${to}" -depth 16 \
        "${work}/cool.png" -compose Over -composite \
        "${work}/warm.png" -compose Over -composite \
        -filter Gaussian -resize "${W}x${H}!" \
        "${work}/rings.png" -compose Over -composite \
        -depth 16 "${work}/${name}.png"
    # A little grain hides the steps an 8-bit gradient would otherwise show.
    magick "${work}/${name}.png" -seed 7 -attenuate "${grain}" +noise Gaussian \
        -depth 8 -strip -sampling-factor 4:4:4 -quality 93 \
        "${out}/linuxhint-wallpaper-${name}.jpg"
}

paint light '#F7F5F1' '#E7EAEE' '#EEF2F6' 0.34 '#FFFFFF8C' 0.05
paint dark '#0F1318' '#181D25' '#1D2632' 0.20 '#FFFFFF09' 0.07

# Login and lock screen: the dark picture with a small mark in the corner
# the light comes from, its bulb glowing.
mark="$(find_asset linuxhint-mark-white.png "${here}" "${here}/../logo" /usr/share/linuxhint/branding)"
glow="$(find_asset glow.png "${here}" \
    "${here}/../../system_files/usr/share/plymouth/themes/linuxhint" \
    /usr/share/plymouth/themes/linuxhint)"
mw=$((W * 75 / 1000))
mh="$(magick "${mark}" -resize "${mw}x" -format '%h' info:)"
mx=$((W - mw - W * 62 / 1000))
my=$((H - mh - H * 115 / 1000))
gs=$((mw * 2))
# The bulb sits at 82.56 % / 23.41 % of the mark (see make-assets.sh).
gx=$((mx + mw * 8256 / 10000 - gs / 2))
gy=$((my + mh * 2341 / 10000 - gs / 2))
magick "${work}/dark.png" \
    \( "${glow}" -filter Triangle -resize "${gs}x${gs}" \) \
    -geometry "+${gx}+${gy}" -compose Over -composite \
    \( "${mark}" -resize "${mw}x" \) -geometry "+${mx}+${my}" -compose Over -composite \
    -seed 7 -attenuate 0.07 +noise Gaussian \
    -depth 8 -strip -sampling-factor 4:4:4 -quality 93 \
    "${out}/linuxhint-wallpaper-login.jpg"

echo "render-wallpapers: wrote ${W}x${H} pictures to ${out}"
