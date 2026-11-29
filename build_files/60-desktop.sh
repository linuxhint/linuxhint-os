#!/usr/bin/env bash
# The LinuxHint OS desktop: our look and layout, plain app names and the
# everyday apps. Everything here is explained in docs/BRANDING.md.
#
# The files this script works with come from system_files/ (already copied
# to / by build.sh):
#   /usr/share/linuxhint/branding/          logo and wallpaper sources
#   /usr/share/plasma/look-and-feel/org.linuxhint.*   the global themes
#   /usr/share/wallpapers/LinuxHint*/       wallpaper packages (metadata only)
#   /etc/xdg/                               defaults for new users
set -euo pipefail

BRANDING=/usr/share/linuxhint/branding
APPS=/usr/share/applications
THEMES=/usr/share/plasma/look-and-feel
OS_RELEASE=/usr/lib/os-release

fail() {
    echo "60-desktop: $*" >&2
    exit 1
}

# ---------------------------------------------------------------------------
# 1. Packages
# ---------------------------------------------------------------------------

# Fedora's trademarked artwork goes, the neutral set comes in. generic-logos
# provides the same "system-logos" name the desktop packages ask for.
if rpm -q fedora-logos >/dev/null 2>&1; then
    dnf5 -y swap fedora-logos generic-logos
else
    dnf5 -y install generic-logos
fi

# The page that says "Welcome to Fedora!". plasma-lookandfeel-fedora stays
# because plasma-workspace requires it; it is simply no longer the default.
if rpm -q plasma-welcome-fedora >/dev/null 2>&1; then
    dnf5 -y remove --no-autoremove plasma-welcome-fedora
fi

# Everyday apps, installed in the image so they work without a network.
#   librsvg2-tools is only needed below, to turn our SVG artwork into PNG.
#   The OpenH264 packages are kept out on purpose: see "Video and audio
#   formats" in docs/BRANDING.md.
dnf5 -y install --exclude=openh264,mozilla-openh264 \
    librsvg2-tools \
    okular \
    gwenview \
    kcalc \
    libreoffice-writer \
    libreoffice-calc \
    libreoffice-impress \
    libreoffice-kf6 \
    haruna \
    elisa-player

for package in fedora-logos plasma-welcome-fedora openh264 mozilla-openh264; do
    if rpm -q "${package}" >/dev/null 2>&1; then
        fail "${package} must not be in the image"
    fi
done

# ---------------------------------------------------------------------------
# 2. Logo and icons
# ---------------------------------------------------------------------------

for asset in linuxhint-logo.svg linuxhint-start.svg \
    linuxhint-logo-horizontal.svg linuxhint-logo-horizontal-white.svg; do
    [[ -s "${BRANDING}/${asset}" ]] || fail "missing brand asset ${BRANDING}/${asset}"
done

ICONS=/usr/share/icons/hicolor/scalable/apps
install -D -m 0644 "${BRANDING}/linuxhint-logo.svg" "${ICONS}/linuxhint-logo.svg"
install -D -m 0644 "${BRANDING}/linuxhint-start.svg" "${ICONS}/linuxhint-start.svg"
# "start-here" is the name most desktops use for the start button, and
# generic-logos ships its own picture under the old Fedora icon names.
install -D -m 0644 "${BRANDING}/linuxhint-start.svg" "${ICONS}/start-here.svg"
install -D -m 0644 "${BRANDING}/linuxhint-logo.svg" "${ICONS}/fedora-logo-icon.svg"

# Classic logo locations, for programs that do not use icon names.
PIXMAPS=/usr/share/pixmaps
# generic-logos hard-links some of its files to each other. Remove them
# first so that each name gets its own picture.
rm -f "${PIXMAPS}/system-logo-white.png" "${PIXMAPS}/fedora-logo.png" \
    "${PIXMAPS}/fedora-logo-small.png" "${PIXMAPS}/fedora-logo-sprite.svg"
install -D -m 0644 "${BRANDING}/linuxhint-logo.svg" "${PIXMAPS}/linuxhint-logo.svg"
rsvg-convert -w 256 -h 256 "${BRANDING}/linuxhint-logo.svg" -o "${PIXMAPS}/linuxhint-logo.png"
rsvg-convert -h 96 "${BRANDING}/linuxhint-logo-horizontal.svg" -o "${PIXMAPS}/linuxhint-logo-horizontal.png"
rsvg-convert -h 96 "${BRANDING}/linuxhint-logo-horizontal-white.svg" -o "${PIXMAPS}/system-logo-white.png"
rsvg-convert -w 256 -h 256 "${BRANDING}/linuxhint-logo.svg" -o "${PIXMAPS}/fedora-logo.png"
rsvg-convert -w 48 -h 48 "${BRANDING}/linuxhint-logo.svg" -o "${PIXMAPS}/fedora-logo-small.png"
install -m 0644 "${BRANDING}/linuxhint-logo.svg" "${PIXMAPS}/fedora-logo-sprite.svg"

if command -v gtk-update-icon-cache >/dev/null 2>&1; then
    gtk-update-icon-cache -f -q /usr/share/icons/hicolor || true
fi

# ---------------------------------------------------------------------------
# 3. Wallpapers and theme previews
# ---------------------------------------------------------------------------

# make_wallpaper PACKAGE SOURCE
# SOURCE is a file name without extension in ${BRANDING}. A ready-made
# 3840x2160 .png or .jpg wins over the .svg, which is rendered here.
make_wallpaper() {
    local dir="/usr/share/wallpapers/$1/contents/images" src="${BRANDING}/$2"
    [[ -f "/usr/share/wallpapers/$1/metadata.json" ]] || fail "missing wallpaper package $1"
    mkdir -p "${dir}"
    if [[ -f "${src}.png" ]]; then
        install -m 0644 "${src}.png" "${dir}/3840x2160.png"
    elif [[ -f "${src}.jpg" ]]; then
        install -m 0644 "${src}.jpg" "${dir}/3840x2160.jpg"
    elif [[ -f "${src}.svg" ]]; then
        rsvg-convert -w 3840 -h 2160 "${src}.svg" -o "${dir}/3840x2160.png"
        rsvg-convert -w 1920 -h 1080 "${src}.svg" -o "${dir}/1920x1080.png"
    else
        fail "no wallpaper source ${src}.{png,jpg,svg}"
    fi
}

make_wallpaper LinuxHint linuxhint-wallpaper-light
make_wallpaper LinuxHintDark linuxhint-wallpaper-dark

# Small pictures for Settings > Global Theme: the wallpaper with a sketch of
# the panels on top. Cosmetic only, so a missing ImageMagick is not an error.
# make_preview THEME WALLPAPER-PACKAGE taskbar|dock PANEL-COLOUR
make_preview() {
    local out="${THEMES}/$1/contents/previews" wall
    wall="$(find "/usr/share/wallpapers/$2/contents/images" -name '3840x2160.*' | head -n 1)"
    mkdir -p "${out}"
    if [[ "$3" == taskbar ]]; then
        magick "${wall}" -resize '600x338!' \
            -fill "$4" -draw 'rectangle 0,314 600,338' \
            -fill '#12A594' -draw 'roundrectangle 6,318 22,334 3,3' \
            -fill '#8C9AA5' -draw 'roundrectangle 34,318 50,334 3,3 roundrectangle 56,318 72,334 3,3 roundrectangle 78,318 94,334 3,3' \
            "${out}/preview.png"
    else
        magick "${wall}" -resize '600x338!' \
            -fill "$4" -draw 'rectangle 0,0 600,12' \
            -fill "$4" -draw 'roundrectangle 220,304 380,332 8,8' \
            -fill '#12A594' -draw 'roundrectangle 3,2 11,10 2,2' \
            -fill '#8C9AA5' -draw 'roundrectangle 232,310 248,326 3,3 roundrectangle 262,310 278,326 3,3 roundrectangle 292,310 308,326 3,3 roundrectangle 322,310 338,326 3,3 roundrectangle 352,310 368,326 3,3' \
            "${out}/preview.png"
    fi
    magick "${wall}" -resize '1920x1080!' -quality 88 "${out}/fullscreenpreview.jpg"
}

if command -v magick >/dev/null 2>&1; then
    make_preview org.linuxhint.desktop LinuxHint taskbar '#EFF0F1'
    make_preview org.linuxhint.dark.desktop LinuxHintDark taskbar '#2A2E32'
    make_preview org.linuxhint.mac.desktop LinuxHint dock '#EFF0F1'
    make_preview org.linuxhint.macdark.desktop LinuxHintDark dock '#2A2E32'
else
    echo "60-desktop: ImageMagick not found, global theme previews skipped"
fi

# ---------------------------------------------------------------------------
# 4. Make our look the default
# ---------------------------------------------------------------------------

for theme in org.linuxhint.desktop org.linuxhint.dark.desktop \
    org.linuxhint.mac.desktop org.linuxhint.macdark.desktop; do
    for part in metadata.json contents/defaults contents/layouts/defaults \
        contents/layouts/org.kde.plasma.desktop-layout.js \
        contents/plasmoidsetupscripts/org.kde.plasma.kickoff.js; do
        [[ -s "${THEMES}/${theme}/${part}" ]] || fail "missing ${THEMES}/${theme}/${part}"
    done
done

# New users get org.linuxhint.desktop through /etc/xdg/kdeglobals, which is
# read before Fedora's /usr/share/kde-settings profile. kde-settings owns
# /etc/xdg/kcm-about-distrorc, so put our copy back in case the package
# was touched by the transaction above.
[[ -s /etc/xdg/kdeglobals ]] || fail "missing /etc/xdg/kdeglobals"
install -m 0644 "${CTX}/system_files/etc/xdg/kcm-about-distrorc" /etc/xdg/kcm-about-distrorc

# Logo name in os-release (About page fallback, login tools, fastfetch).
if grep -q '^LOGO=' "${OS_RELEASE}"; then
    sed -i 's|^LOGO=.*|LOGO=linuxhint-logo|' "${OS_RELEASE}"
else
    echo 'LOGO=linuxhint-logo' >>"${OS_RELEASE}"
fi

# Login screen (Plasma Login Manager). Its distro defaults file is the
# documented place for the default background.
LOGIN_DEFAULTS=/usr/lib/plasmalogin/defaults.conf
[[ -f "${LOGIN_DEFAULTS}" ]] || fail "missing ${LOGIN_DEFAULTS} (has the login manager changed?)"
sed -i 's|file:///usr/share/wallpapers/[^/]*/|file:///usr/share/wallpapers/LinuxHint/|' "${LOGIN_DEFAULTS}"
grep -q '^Image=file:///usr/share/wallpapers/LinuxHint/$' "${LOGIN_DEFAULTS}" ||
    fail "could not set the login screen background in ${LOGIN_DEFAULTS}"

# Fedora points "Default" at its own wallpaper; anything that still asks for
# the default wallpaper should get ours.
ln -sfn LinuxHint /usr/share/wallpapers/Default

# Computer name. The early start-up image (initramfs) that comes with the
# base system still carries Fedora's os-release, so a fresh system would
# call itself "fedora". This hands systemd the default name on the kernel
# command line instead. A name chosen by the user (/etc/hostname) always
# wins over it.
install -d -m 0755 /usr/lib/bootc/kargs.d
cat >/usr/lib/bootc/kargs.d/20-linuxhint-hostname.toml <<'EOF'
# Default computer name until the user picks one. See docs/BRANDING.md.
kargs = ["systemd.set_credential=system.hostname:linuxhint"]
EOF

# Boot splash. The stock spinner theme draws watermark.png when that file
# exists. It came from fedora-logos and is gone from the system now, but the
# initramfs keeps its own copy from when Fedora built it. Until we rebuild
# the initramfs, the splash is started from the installed system instead,
# a moment later and without the Fedora logo.
rm -f /usr/share/plymouth/themes/spinner/watermark.png
cat >/usr/lib/bootc/kargs.d/21-linuxhint-boot-splash.toml <<'EOF'
# Skip the boot splash copy stored in the initramfs. See docs/BRANDING.md.
kargs = ["rd.plymouth=0"]
EOF

# ---------------------------------------------------------------------------
# 5. Plain-language app names
# ---------------------------------------------------------------------------

# rename_app FILE NAME
# Sets the English name of an app (Name= and Name[en_GB]= in the main
# section). Other languages and GenericName are left alone. A missing file
# stops the build, so a renamed or dropped package cannot go unnoticed.
rename_app() {
    local file="${APPS}/$1" name="$2" tmp
    [[ -f "${file}" ]] || fail "cannot rename $1: ${file} does not exist"
    tmp="$(mktemp)"
    awk -v name="${name}" '
        /^\[/ { main = ($0 == "[Desktop Entry]") }
        main && /^Name(\[en(_[A-Z][A-Z])?\])?=/ { sub(/=.*/, "=" name) }
        { print }
    ' "${file}" >"${tmp}"
    cat "${tmp}" >"${file}"
    rm -f "${tmp}"
    grep -qxF "Name=${name}" "${file}" || fail "renaming $1 to '${name}' did not work"
}

rename_app org.kde.discover.desktop "App Store"
rename_app org.kde.dolphin.desktop "Files"
rename_app systemsettings.desktop "Settings"
rename_app org.kde.konsole.desktop "Terminal"
rename_app org.kde.kwrite.desktop "Text Editor"
rename_app org.kde.okular.desktop "Document Viewer"
# Okular's per-format entries are what "Open With" shows for a PDF.
for entry in "${APPS}"/okularApplication_*.desktop; do
    rename_app "${entry##*/}" "Document Viewer"
done
rename_app org.kde.gwenview.desktop "Image Viewer"
rename_app org.kde.spectacle.desktop "Screenshot"
rename_app org.kde.ark.desktop "Archives"
rename_app org.kde.kcalc.desktop "Calculator"
rename_app org.kde.plasma-systemmonitor.desktop "Task Manager"
rename_app org.kde.plasma-welcome.desktop "Welcome"
rename_app org.kde.haruna.desktop "Video Player"
rename_app org.kde.elisa.desktop "Music"
rename_app org.kde.filelight.desktop "Disk Usage"
rename_app org.kde.skanpage.desktop "Scanner"
rename_app org.kde.kinfocenter.desktop "System Information"

# Ctrl+Shift+Esc opens Task Manager, next to the stock Meta+Esc.
sed -i 's|^X-KDE-Shortcuts=Meta+Esc$|X-KDE-Shortcuts=Meta+Esc,Ctrl+Shift+Esc|' \
    "${APPS}/org.kde.plasma-systemmonitor.desktop"

# ---------------------------------------------------------------------------
# 6. Default apps for file types
# ---------------------------------------------------------------------------

# /etc/xdg/mimeapps.list (from system_files) names these apps. Stop the
# build if one of them is not there, so a file type never points at nothing.
[[ -s /etc/xdg/mimeapps.list ]] || fail "missing /etc/xdg/mimeapps.list"
while IFS= read -r app; do
    [[ -f "${APPS}/${app}" ]] || fail "/etc/xdg/mimeapps.list names ${app}, which is not installed"
done < <(sed -n 's/^[^#[][^=]*=//p' /etc/xdg/mimeapps.list | tr ';' '\n' | sed '/^$/d' | sort -u)

echo "60-desktop: done"
