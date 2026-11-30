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
# The look: soft dunes in front of a low sun, in the colours of the logo's
# bulb. "Light" is early morning: pale sky, peach and coral dunes. "Dark" is
# the last light of the evening: deep indigo sky, violet and ember dunes.
# The upper left stays calm for desktop icons, and the lowest dune is the
# darkest so a dock or taskbar sits well on it. The login picture is the
# dark one with a small glowing mark in the corner.
set -euo pipefail

out="${1:?usage: render-wallpapers.sh OUTDIR [WIDTH HEIGHT]}"
W="${2:-3840}"
H="${3:-2160}"
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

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

# The dunes are soft shapes with no fine detail, so they are drawn at half
# size and enlarged. That keeps the image build quick.
w=$((W / 2))
h=$((H / 2))

# crest BASE AMP FREQ PHASE
# Corner points of one dune: a gentle wave whose top is BASE of the way down
# the picture, filled to the bottom edge.
crest() {
    awk -v W="${w}" -v H="${h}" -v base="$1" -v amp="$2" -v f="$3" -v ph="$4" 'BEGIN {
        printf "0,%d ", H
        n = 96
        for (i = 0; i <= n; i++) {
            x = i / n
            y = base + amp * sin(6.28318 * (f * x + ph)) + amp * 0.45 * sin(6.28318 * (f * 2.3 * x + ph * 1.7))
            printf "%d,%d ", x * W, y * H
        }
        printf "%d,%d", W, H
    }'
}

# dune BASE AMP FREQ PHASE TOP-COLOUR BOTTOM-COLOUR LIGHT-STRENGTH LIGHT-COLOUR
# Paints one dune onto ${work}/canvas.png: a colour fading downwards, with
# light catching the top edge.
dune() {
    local points
    points="$(crest "$1" "$2" "$3" "$4")"
    magick -size "${w}x${h}" xc:black -fill white -draw "polygon ${points}" \
        -blur 0x1.2 "${work}/mask.png"
    magick "${work}/mask.png" \
        \( +clone -roll "+0+$((h / 28))" -blur "0x$((h / 60))" \) \
        -compose MinusSrc -composite -evaluate Multiply "$7" "${work}/edge.png"
    magick -size "${w}x${h}" "gradient:$5-$6" "${work}/mask.png" \
        -alpha off -compose CopyOpacity -composite "${work}/fill.png"
    magick "${work}/canvas.png" "${work}/fill.png" -compose Over -composite \
        \( -size "${w}x${h}" "xc:$8" "${work}/edge.png" -alpha off -compose CopyOpacity -composite \) \
        -compose Screen -composite -depth 16 "${work}/canvas.png"
}

# sun COLOUR SIZE-PERCENT COMPOSE
# A soft round light behind the dunes, right of the middle.
sun() {
    local d=$((w * $2 / 100))
    magick "${work}/canvas.png" \
        \( -size "${d}x${d}" "radial-gradient:$1-$1""00" \) \
        -gravity center -geometry "+$((w / 5))+$((h / 9))" -compose "$3" -composite \
        -depth 16 "${work}/canvas.png"
}

# finish NAME GRAIN
# Enlarge to full size. A little grain hides the steps an 8-bit gradient
# would otherwise show.
finish() {
    magick "${work}/canvas.png" -filter Gaussian -resize "${W}x${H}!" -depth 16 "${work}/$1.png"
    magick "${work}/$1.png" -seed 7 -attenuate "$2" +noise Gaussian \
        -depth 8 -strip -sampling-factor 4:4:4 -quality 93 \
        "${out}/linuxhint-wallpaper-$1.jpg"
}

# --- Light: morning ---------------------------------------------------------
magick -size "${w}x${h}" 'gradient:#E9EFFA-#FFE9D6' -depth 16 "${work}/canvas.png"
sun '#FFB36B' 100 Multiply
sun '#FFF1DC' 34 Screen
dune 0.60 0.035 0.9 0.10 '#FFD3B0' '#FFC2A0' 0.50 '#FFFFFF'
dune 0.68 0.040 1.1 0.55 '#FFB98A' '#FFA98A' 0.50 '#FFFFFF'
dune 0.76 0.035 0.8 0.30 '#FF9A6A' '#F58A7A' 0.50 '#FFFFFF'
dune 0.84 0.030 1.3 0.80 '#F27A5E' '#D9647A' 0.40 '#FFE0C0'
dune 0.92 0.025 1.0 0.05 '#C9527A' '#8E3C7E' 0.30 '#FFD0C0'
finish light 0.06

# --- Dark: evening ----------------------------------------------------------
magick -size "${w}x${h}" 'gradient:#080C26-#34124F' -depth 16 "${work}/canvas.png"
sun '#FF6A3D' 84 Screen
sun '#FFD9A0' 30 Screen
dune 0.60 0.035 0.9 0.10 '#7A1E6C' '#3A1050' 0.55 '#FFB070'
dune 0.68 0.040 1.1 0.55 '#A8245C' '#4A1248' 0.50 '#FF9A5A'
dune 0.76 0.035 0.8 0.30 '#D1403A' '#5A1440' 0.45 '#FFB36B'
dune 0.84 0.030 1.3 0.80 '#7B1E4E' '#2A0E36' 0.35 '#FF8A4A'
dune 0.92 0.025 1.0 0.05 '#2A1040' '#10081E' 0.25 '#C0507A'
finish dark 0.08

# Login and lock screen: the dark picture with a small mark in the bottom
# right corner, its bulb glowing.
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
