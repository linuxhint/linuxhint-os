#!/usr/bin/env bash
# Build every derived brand picture from the LinuxHint logo.
#
#   branding/make-assets.sh                 rebuild from branding/logo/
#   branding/make-assets.sh --from DIR      first refresh branding/logo/ from
#                                           the original logo files in DIR
#   branding/make-assets.sh --mock DIR      also write preview pictures of
#                                           the start-up screens into DIR
#
# Needs ImageMagick 7 (the "magick" command). To get the same result on any
# computer, run it in the container the image itself is built from:
#
#   podman run --rm -v "$PWD":/repo quay.io/fedora/fedora:45 sh -c \
#       'dnf5 -y -q install ImageMagick && /repo/branding/make-assets.sh'
#
# (On a Linux computer with SELinux, write "$PWD":/repo:Z.)
#
# What it writes (all of it is committed):
#   branding/logo/                     the logo, sized for the image build
#   system_files/usr/share/plymouth/themes/linuxhint/*.png        boot splash
#   system_files/usr/share/plasma/look-and-feel/org.linuxhint.desktop/
#       contents/splash/images/*.png                              desktop splash
# and then runs branding/sync.sh. Icons in all sizes and the wallpapers
# (branding/wallpapers/render-wallpapers.sh) are made later, during the
# image build (build_files/60-desktop.sh).
#
# See docs/BRANDING.md.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
repo="$(cd "${here}/.." && pwd)"
logo="${here}/logo"
plymouth="${repo}/system_files/usr/share/plymouth/themes/linuxhint"
splash="${repo}/system_files/usr/share/plasma/look-and-feel/org.linuxhint.desktop/contents/splash/images"

from=""
mock=""
while [[ $# -gt 0 ]]; do
    case "$1" in
        --from) from="$2"; shift 2 ;;
        --mock) mock="$2"; shift 2 ;;
        *) echo "usage: $0 [--from DIR] [--mock DIR]" >&2; exit 2 ;;
    esac
done

command -v magick >/dev/null 2>&1 || {
    echo "make-assets: ImageMagick 7 (magick) is needed" >&2
    exit 1
}

work="$(mktemp -d)"
trap 'rm -rf "${work}"' EXIT

# The palette. ORANGE is the colour of the bulb in the logo files.
ORANGE='#FA7100'
ORANGE_LIGHT='#FFA347'
NIGHT='#0B0D10'
TILE='#14171C'

# Write a PNG without time stamps, so that the same input gives the same
# file. Arguments are passed to magick before the output name.
png() {
    local out="${*: -1}"
    magick "${@:1:$#-1}" -strip -define png:exclude-chunks=date,time \
        -define png:compression-level=9 "${out}"
}

# ---------------------------------------------------------------------------
# 1. The logo itself, from the original files
# ---------------------------------------------------------------------------

if [[ -n "${from}" ]]; then
    for name in 'Asset 10@4x.png' 'Asset 9@4x.png' 'Asset 8@4x.png'; do
        [[ -s "${from}/${name}" ]] || {
            echo "make-assets: ${from}/${name} not found" >&2
            exit 1
        }
    done
    mkdir -p "${logo}"
    # The mark: winking face in braces with the bulb. Black and orange.
    png "${from}/Asset 10@4x.png" -resize 1024x "${logo}/linuxhint-mark.png"
    # The mark with its wordmark, for light and for dark backgrounds.
    png "${from}/Asset 9@4x.png" -resize 1600x "${logo}/linuxhint-logo-full.png"
    png "${from}/Asset 8@4x.png" -resize 1600x "${logo}/linuxhint-logo-full-white.png"
fi

[[ -s "${logo}/linuxhint-mark.png" ]] || {
    echo "make-assets: ${logo}/linuxhint-mark.png is missing (use --from DIR once)" >&2
    exit 1
}

# The mark for dark backgrounds: every pixel that is not orange turns white.
# The edges of the original are pure colours with a soft alpha channel, so
# changing the colour and keeping the alpha leaves no dark fringe.
magick "${logo}/linuxhint-mark.png" -alpha extract "${work}/alpha.png"
magick "${logo}/linuxhint-mark.png" -alpha off -fuzz 35% \
    -fill black +opaque "${ORANGE}" -fill white -opaque "${ORANGE}" \
    "${work}/is-orange.png"
magick "${work}/alpha.png" "${work}/is-orange.png" -compose Multiply -composite \
    "${work}/orange-alpha.png"
magick "${work}/alpha.png" \( "${work}/is-orange.png" -negate \) -compose Multiply -composite \
    "${work}/ink-alpha.png"
magick -size "$(magick identify -format '%wx%h' "${logo}/linuxhint-mark.png")" \
    "xc:${ORANGE}" "${work}/orange-alpha.png" -alpha off -compose CopyOpacity -composite \
    "PNG32:${work}/orange-layer.png"
magick -size "$(magick identify -format '%wx%h' "${logo}/linuxhint-mark.png")" \
    xc:white "${work}/ink-alpha.png" -alpha off -compose CopyOpacity -composite \
    "PNG32:${work}/white-layer.png"
png "${work}/orange-layer.png" "${work}/white-layer.png" -compose DstOver -composite \
    "${logo}/linuxhint-mark-white.png"

# The bulb on its own (glass and socket, without the rays): the largest
# orange shapes. Used for the start button and as the light source of the
# glow.
magick "${work}/orange-alpha.png" -threshold 50% \
    -define connected-components:area-threshold=2200 \
    -define connected-components:mean-color=true \
    -connected-components 8 -threshold 50% "${work}/bulb-mask-hard.png"
magick "${work}/orange-alpha.png" \
    \( "${work}/bulb-mask-hard.png" -morphology Dilate Disk:2.5 \) \
    -compose Multiply -composite "${work}/bulb-alpha.png"
magick -size "$(magick identify -format '%wx%h' "${logo}/linuxhint-mark.png")" \
    "xc:${ORANGE}" "${work}/bulb-alpha.png" -alpha off -compose CopyOpacity -composite \
    "PNG32:${work}/bulb-layer.png"

# Start button: the bulb with its rays, cut out of the mark and centred in
# a square. The whole mark is unreadable at 22 px; the bulb is one bold
# shape in one colour that shows on light and on dark panels alike.
magick "${work}/orange-layer.png" -trim +repage -resize 236x236 \
    -background none -gravity center -extent 256x256 "${work}/start-rays.png"
magick "${work}/bulb-layer.png" -trim +repage -resize 226x226 \
    -background none -gravity center -extent 256x256 "${work}/start-plain.png"
png "${work}/start-rays.png" "${logo}/linuxhint-start.png"
# Below 32 px the rays turn into specks, so small sizes use the bulb alone.
png "${work}/start-plain.png" "${logo}/linuxhint-start-small.png"

# App icon: the white mark on a dark rounded tile, so that it reads on any
# background (About page, Welcome, menus).
magick -size 512x512 xc:none -fill "${TILE}" \
    -draw 'roundrectangle 0,0 511,511 112,112' "${work}/tile.png"
magick "${logo}/linuxhint-mark-white.png" -resize 372x "${work}/tile-mark.png"
png "${work}/tile.png" "${work}/tile-mark.png" -gravity center -geometry +4+0 \
    -compose Over -composite "${logo}/linuxhint-icon.png"

echo "make-assets: logo files written to ${logo}"

# ---------------------------------------------------------------------------
# 2. The glow
# ---------------------------------------------------------------------------
#
# The bulb is the light source. Three pictures are stacked on the dark
# background, from back to front:
#   glow   a soft orange halo centred on the bulb (its opacity breathes)
#   mark   the white mark with the orange bulb (steady)
#   lit    a lighter orange that covers only the bulb and its rays (fades in
#          and out with the halo, so the bulb itself seems to brighten)

mark_w="$(magick identify -format '%w' "${logo}/linuxhint-mark.png")"
mark_h="$(magick identify -format '%h' "${logo}/linuxhint-mark.png")"
# Centre of the glass of the bulb, as a fraction of the mark. Measured on
# the original (1250,265 of 1514x1132). Change it if the logo changes.
BULB_X=0.8256
BULB_Y=0.2341
# The halo picture is a square this many times as wide as the mark. The
# boot splash script and Splash.qml use the same number.
GLOW_RATIO=2

# Halo: drawn at a quarter of the mark's own scale and stretched on screen.
# A blur has no fine detail, so nothing is lost and the file stays small.
glow_px=512
unit="$(magick identify -format '%[fx:'"${glow_px}"'/('"${GLOW_RATIO}"'*w)]' "${logo}/linuxhint-mark.png")"
magick "${work}/orange-alpha.png" -resize "$(magick identify -format '%[fx:'"${unit}"'*100]' xc:)%" \
    "${work}/orange-small.png"
ox="$(magick identify -format '%[fx:round('"${glow_px}"'/2-'"${BULB_X}"'*w)]' "${work}/orange-small.png")"
oy="$(magick identify -format '%[fx:round('"${glow_px}"'/2-'"${BULB_Y}"'*h)]' "${work}/orange-small.png")"
# a. light hugging the bulb and its rays
magick -size "${glow_px}x${glow_px}" xc:black "${work}/orange-small.png" \
    -geometry "+${ox}+${oy}" -compose Over -composite \
    -blur 0x9 -evaluate Multiply 0.95 "${work}/glow-tight.png"
# b. a round halo, c. a wide and faint bloom that reaches zero at the edge
magick -size "${glow_px}x${glow_px}" radial-gradient:white-black \
    -fx 'dd=(1-u)*0.5; 0.50*exp(-(dd*dd)/(2*0.105*0.105))' "${work}/glow-mid.png"
magick -size "${glow_px}x${glow_px}" radial-gradient:white-black \
    -fx 'dd=(1-u)*0.5; dd>=0.5 ? 0 : 0.22*exp(-(dd*dd)/(2*0.20*0.20))*pow(cos(dd*pi),1.6)' \
    "${work}/glow-wide.png"
magick "${work}/glow-tight.png" "${work}/glow-mid.png" -compose Screen -composite \
    "${work}/glow-wide.png" -compose Screen -composite -depth 16 "${work}/glow-alpha.png"
# Colour: brand orange, a little lighter where the light is strongest.
magick "${work}/glow-alpha.png" \
    \( -size 1x256 "gradient:${ORANGE_LIGHT}-${ORANGE}" -rotate 90 \) -clut \
    "${work}/glow-colour.png"
magick "${work}/glow-colour.png" "${work}/glow-alpha.png" -alpha off \
    -compose CopyOpacity -composite -depth 8 "PNG32:${work}/glow.png"

# build_set WIDTH DIR SUFFIX
# The mark and its "lit" overlay at one size.
build_set() {
    local w="$1" dir="$2" suffix="$3"
    png "${logo}/linuxhint-mark-white.png" -resize "${w}x" "${dir}/mark${suffix}.png"
    # Lit overlay: light orange, strongest at the centre of the glass.
    magick "${work}/orange-alpha.png" \
        \( -size "${mark_w}x${mark_h}" xc:black -fill white \
           -draw "circle $(magick identify -format '%[fx:'"${BULB_X}"'*w],%[fx:'"${BULB_Y}"'*h] %[fx:'"${BULB_X}"'*w+w*0.085],%[fx:'"${BULB_Y}"'*h]' "${logo}/linuxhint-mark.png")" \
           -blur 0x38 -level 0%,100%,1.0 -evaluate Multiply 0.75 -evaluate Add 25% \) \
        -compose Multiply -composite "${work}/lit-alpha.png"
    magick -size "${mark_w}x${mark_h}" "xc:${ORANGE_LIGHT}" "${work}/lit-alpha.png" \
        -alpha off -compose CopyOpacity -composite "PNG32:${work}/lit.png"
    png "${work}/lit.png" -resize "${w}x" "${dir}/lit${suffix}.png"
}

# Boot splash (Plymouth). Three sizes, so the script never has to shrink a
# picture with fine lines: small screens, Full HD class, 4K class.
mkdir -p "${plymouth}"
build_set 240 "${plymouth}" -s
build_set 320 "${plymouth}" -m
build_set 640 "${plymouth}" -l
png "${work}/glow.png" "${plymouth}/glow.png"

# Password box, bullet and the thin progress line of the boot splash.
png -size 320x40 xc:none -fill '#FFFFFF14' -stroke '#FFFFFF47' -strokewidth 1 \
    -draw 'roundrectangle 0.5,0.5 319.5,39.5 20,20' "${plymouth}/entry.png"
png -size 10x10 xc:none -fill '#F2F3F5' -draw 'circle 4.5,4.5 4.5,0.6' "${plymouth}/bullet.png"
png -size 200x2 'xc:#FFFFFF24' "${plymouth}/progress-track.png"
png -size 200x2 "xc:${ORANGE}" "${plymouth}/progress-bar.png"

# Desktop start-up splash (Plasma). Qt scales pictures well, one size is
# enough.
mkdir -p "${splash}"
build_set 640 "${splash}" ""
png "${work}/glow.png" "${splash}/glow.png"

echo "make-assets: splash pictures written"

# ---------------------------------------------------------------------------
# 3. Copy the sources into the image tree
# ---------------------------------------------------------------------------

"${here}/sync.sh"

# ---------------------------------------------------------------------------
# 4. Optional preview pictures
# ---------------------------------------------------------------------------

# frame OUT WIDTH HEIGHT SUFFIX MARK-WIDTH GLOW-OPACITY LIT-OPACITY
# One frame of the start-up screen, put together the way the boot splash
# script and Splash.qml do it.
frame() {
    local out="$1" sw="$2" sh="$3" suffix="$4" w="$5" glow_op="$6" lit_op="$7"
    local h mx my gx gy g
    h="$(magick identify -format '%h' "${plymouth}/mark${suffix}.png")"
    mx=$(((sw - w) / 2))
    my=$(((sh - h) / 2))
    g=$((w * GLOW_RATIO))
    gx="$(magick identify -format '%[fx:round('"${mx}"'+'"${BULB_X}"'*'"${w}"'-'"${g}"'/2)]' xc:)"
    gy="$(magick identify -format '%[fx:round('"${my}"'+'"${BULB_Y}"'*'"${h}"'-'"${g}"'/2)]' xc:)"
    magick -size "${sw}x${sh}" "xc:${NIGHT}" \
        \( "${plymouth}/glow.png" -filter Triangle -resize "${g}x${g}" \
           -channel A -evaluate Multiply "${glow_op}" +channel \) \
        -geometry "+${gx}+${gy}" -compose Over -composite \
        "${plymouth}/mark${suffix}.png" -geometry "+${mx}+${my}" -composite \
        \( "${plymouth}/lit${suffix}.png" -channel A -evaluate Multiply "${lit_op}" +channel \) \
        -geometry "+${mx}+${my}" -composite "${out}"
}

if [[ -n "${mock}" ]]; then
    mkdir -p "${mock}"
    frame "${mock}/boot-1920x1080-dim.png" 1920 1080 -m 320 0.45 0
    frame "${mock}/boot-1920x1080-bright.png" 1920 1080 -m 320 1 0.85
    frame "${mock}/boot-1366x768-bright.png" 1366 768 -s 240 1 0.85
    frame "${mock}/boot-3840x2160-bright.png" 3840 2160 -l 640 1 0.85
    echo "make-assets: previews written to ${mock}"
fi
