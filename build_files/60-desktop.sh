#!/usr/bin/env bash
# The LinuxHint OS desktop: our look and layout, plain app names and the
# everyday apps. Everything here is explained in docs/BRANDING.md.
#
# The files this script works with come from system_files/ (already copied
# to / by build.sh):
#   /usr/share/linuxhint/branding/          the logo and the wallpaper recipe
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
#   The OpenH264 packages are kept out on purpose: see "Video and audio
#   formats" in docs/BRANDING.md.
dnf5 -y install --exclude=openh264,mozilla-openh264 \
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

# The logo is kept as PNG files (there is no vector original). ImageMagick
# sizes them and draws the wallpapers. It is part of the base system; if a
# future base drops it, it is installed for this script only.
magick_added=0
if ! command -v magick >/dev/null 2>&1; then
    dnf5 -y install ImageMagick
    magick_added=1
fi

for asset in linuxhint-mark.png linuxhint-mark-white.png \
    linuxhint-logo-full.png linuxhint-logo-full-white.png \
    linuxhint-icon.png linuxhint-start.png linuxhint-start-small.png \
    render-wallpapers.sh; do
    [[ -s "${BRANDING}/${asset}" ]] || fail "missing brand asset ${BRANDING}/${asset}"
done

HICOLOR=/usr/share/icons/hicolor
# generic-logos ships its own drawings under these names. Remove them so
# that ours are the only ones.
rm -f "${HICOLOR}/scalable/apps/start-here.svg" \
    "${HICOLOR}/scalable/places/start-here.svg" \
    "${HICOLOR}/scalable/apps/fedora-logo-icon.svg" \
    "${HICOLOR}/scalable/apps/fedora-logo-sprite.svg"

# icon NAME SIZE SOURCE [CONTEXT]
# One size of one icon, as /usr/share/icons/hicolor/SIZExSIZE/CONTEXT/NAME.png.
icon() {
    local dir="${HICOLOR}/$2x$2/${4:-apps}"
    install -d -m 0755 "${dir}"
    magick "${BRANDING}/$3" -resize "$2x$2" -strip "${dir}/$1.png"
}

for size in 16 22 24 32 48 64 96 128 256 512; do
    # linuxhint-logo: About page, LOGO= in os-release, Welcome. The old
    # Fedora icon name is kept because some programs still ask for it.
    icon linuxhint-logo "${size}" linuxhint-icon.png
    icon fedora-logo-icon "${size}" linuxhint-icon.png
    # Start button: the bulb of the logo. With its rays from 32 px up,
    # without them below that, where the rays would only be specks.
    if [[ "${size}" -lt 32 ]]; then
        start=linuxhint-start-small.png
    else
        start=linuxhint-start.png
    fi
    icon linuxhint-start "${size}" "${start}"
    # "start-here" is the name most desktops use for the start button.
    icon start-here "${size}" "${start}"
    icon start-here "${size}" "${start}" places
done

# Classic logo locations, for programs that do not use icon names.
PIXMAPS=/usr/share/pixmaps
# generic-logos hard-links some of its files to each other. Remove them
# first so that each name gets its own picture.
rm -f "${PIXMAPS}/system-logo-white.png" "${PIXMAPS}/fedora-logo.png" \
    "${PIXMAPS}/fedora-logo-small.png" "${PIXMAPS}/fedora-logo-sprite.svg"
magick "${BRANDING}/linuxhint-icon.png" -resize 256x256 -strip "${PIXMAPS}/linuxhint-logo.png"
magick "${BRANDING}/linuxhint-mark.png" -resize 512x -strip "${PIXMAPS}/linuxhint-mark.png"
magick "${BRANDING}/linuxhint-mark-white.png" -resize 512x -strip "${PIXMAPS}/linuxhint-mark-white.png"
magick "${BRANDING}/linuxhint-logo-full.png" -resize x192 -strip "${PIXMAPS}/linuxhint-logo-full.png"
magick "${BRANDING}/linuxhint-logo-full-white.png" -resize x192 -strip "${PIXMAPS}/linuxhint-logo-full-white.png"
magick "${BRANDING}/linuxhint-logo-full-white.png" -resize x128 -strip "${PIXMAPS}/system-logo-white.png"
magick "${BRANDING}/linuxhint-icon.png" -resize 256x256 -strip "${PIXMAPS}/fedora-logo.png"
magick "${BRANDING}/linuxhint-icon.png" -resize 48x48 -strip "${PIXMAPS}/fedora-logo-small.png"
# One of the old names is an SVG file. Wrap the PNG in a minimal SVG.
{
    printf '<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="256" height="256" viewBox="0 0 256 256">'
    printf '<image width="256" height="256" xlink:href="data:image/png;base64,'
    base64 -w 0 "${PIXMAPS}/linuxhint-logo.png"
    printf '"/></svg>\n'
} >"${PIXMAPS}/fedora-logo-sprite.svg"
chmod 0644 "${PIXMAPS}/fedora-logo-sprite.svg"

if command -v gtk-update-icon-cache >/dev/null 2>&1; then
    gtk-update-icon-cache -f -q "${HICOLOR}" || true
fi

# ---------------------------------------------------------------------------
# 3. Wallpapers and theme previews
# ---------------------------------------------------------------------------

# The wallpapers are drawn here, by the recipe that is kept with the logo,
# so the large pictures do not have to be stored in the repository.
RENDERED="$(mktemp -d)"
bash "${BRANDING}/render-wallpapers.sh" "${RENDERED}"

# make_wallpaper PACKAGE SOURCE
# SOURCE is a file name without extension. A ready-made 3840x2160 .png or
# .jpg in ${BRANDING} wins over the picture that was just drawn.
make_wallpaper() {
    local dir="/usr/share/wallpapers/$1/contents/images" src ext
    [[ -f "/usr/share/wallpapers/$1/metadata.json" ]] || fail "missing wallpaper package $1"
    if [[ -f "${BRANDING}/$2.png" ]]; then
        src="${BRANDING}/$2.png"
    elif [[ -f "${BRANDING}/$2.jpg" ]]; then
        src="${BRANDING}/$2.jpg"
    elif [[ -f "${RENDERED}/$2.jpg" ]]; then
        src="${RENDERED}/$2.jpg"
    else
        fail "no wallpaper source for $2"
    fi
    ext="${src##*.}"
    mkdir -p "${dir}"
    install -m 0644 "${src}" "${dir}/3840x2160.${ext}"
    magick "${src}" -resize '1920x1080!' -strip -quality 93 "${dir}/1920x1080.${ext}"
}

make_wallpaper LinuxHint linuxhint-wallpaper-light
make_wallpaper LinuxHintDark linuxhint-wallpaper-dark
# Login and lock screen: the dark wallpaper with a small glowing mark.
make_wallpaper LinuxHintLogin linuxhint-wallpaper-login
rm -rf "${RENDERED}"

# Small pictures for Settings > Global Theme: the wallpaper with a sketch of
# the panels on top.
# make_preview THEME WALLPAPER-PACKAGE taskbar|dock PANEL-COLOUR
make_preview() {
    local out="${THEMES}/$1/contents/previews" wall
    wall="$(find "/usr/share/wallpapers/$2/contents/images" -name '3840x2160.*' | head -n 1)"
    mkdir -p "${out}"
    if [[ "$3" == taskbar ]]; then
        magick "${wall}" -resize '600x338!' \
            -fill "$4" -draw 'rectangle 0,314 600,338' \
            -fill '#FA7100' -draw 'roundrectangle 6,318 22,334 3,3' \
            -fill '#8C9AA5' -draw 'roundrectangle 34,318 50,334 3,3 roundrectangle 56,318 72,334 3,3 roundrectangle 78,318 94,334 3,3' \
            "${out}/preview.png"
    else
        magick "${wall}" -resize '600x338!' \
            -fill "$4" -draw 'rectangle 0,0 600,12' \
            -fill "$4" -draw 'roundrectangle 220,304 380,332 8,8' \
            -fill '#FA7100' -draw 'roundrectangle 3,2 11,10 2,2' \
            -fill '#8C9AA5' -draw 'roundrectangle 232,310 248,326 3,3 roundrectangle 262,310 278,326 3,3 roundrectangle 292,310 308,326 3,3 roundrectangle 322,310 338,326 3,3 roundrectangle 352,310 368,326 3,3' \
            "${out}/preview.png"
    fi
    magick "${wall}" -resize '1920x1080!' -quality 88 "${out}/fullscreenpreview.jpg"
}

make_preview org.linuxhint.desktop LinuxHint taskbar '#EFF0F1'
make_preview org.linuxhint.dark.desktop LinuxHintDark taskbar '#2A2E32'
make_preview org.linuxhint.mac.desktop LinuxHint dock '#EFF0F1'
make_preview org.linuxhint.macdark.desktop LinuxHintDark dock '#2A2E32'

# Picture of the loading screen for Settings > Splash Screen: the mark in
# the middle of the dark background with the halo behind its bulb, put
# together the way Splash.qml does it (halo twice as wide as the mark,
# centred on the bulb at 82.56 % / 23.41 % of the mark).
SPLASH="${THEMES}/org.linuxhint.desktop/contents/splash"
for part in Splash.qml images/mark.png images/lit.png images/glow.png; do
    [[ -s "${SPLASH}/${part}" ]] || fail "missing ${SPLASH}/${part}"
done
magick -size 600x338 'xc:#0B0D10' \
    \( "${SPLASH}/images/glow.png" -resize 200x200 \) -geometry +233+49 -composite \
    \( "${SPLASH}/images/mark.png" -resize 100x \) -geometry +250+132 -composite \
    -strip "${THEMES}/org.linuxhint.desktop/contents/previews/splash.png"

if [[ "${magick_added}" -eq 1 ]]; then
    dnf5 -y remove ImageMagick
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
sed -i 's|file:///usr/share/wallpapers/[^/]*/|file:///usr/share/wallpapers/LinuxHintLogin/|' "${LOGIN_DEFAULTS}"
grep -q '^Image=file:///usr/share/wallpapers/LinuxHintLogin/$' "${LOGIN_DEFAULTS}" ||
    fail "could not set the login screen background in ${LOGIN_DEFAULTS}"

# Lock screen: the same picture as the login screen.
[[ -s /etc/xdg/kscreenlockerrc ]] || fail "missing /etc/xdg/kscreenlockerrc"
sed -i 's|file:///usr/share/wallpapers/[^/]*/|file:///usr/share/wallpapers/LinuxHintLogin/|' /etc/xdg/kscreenlockerrc
grep -q '^Image=file:///usr/share/wallpapers/LinuxHintLogin/$' /etc/xdg/kscreenlockerrc ||
    fail "could not set the lock screen background in /etc/xdg/kscreenlockerrc"

# Loading screen between login and desktop: ours, for every account that has
# not picked another one. All four global themes name the same one.
[[ -s /etc/xdg/ksplashrc ]] || fail "missing /etc/xdg/ksplashrc"
sed -i 's|^Theme=.*|Theme=org.linuxhint.desktop|' /etc/xdg/ksplashrc
grep -qx 'Theme=org.linuxhint.desktop' /etc/xdg/ksplashrc ||
    fail "could not set the loading screen in /etc/xdg/ksplashrc"
for theme in org.linuxhint.desktop org.linuxhint.dark.desktop \
    org.linuxhint.mac.desktop org.linuxhint.macdark.desktop; do
    grep -qx 'Theme=org.linuxhint.desktop' "${THEMES}/${theme}/contents/defaults" ||
        fail "${theme} does not name our loading screen"
done

# Accent colour: the orange of the logo (#FA7100). Plasma reads AccentColor
# from the [General] group of kdeglobals whenever a colour scheme or global
# theme is applied, and tints the scheme with it.
if ! grep -q '^AccentColor=' /etc/xdg/kdeglobals; then
    printf '\n[General]\nAccentColor=250,113,0\n' >>/etc/xdg/kdeglobals
fi

# Fedora points "Default" at its own wallpaper; anything that still asks for
# the default wallpaper should get ours.
ln -sfn LinuxHint /usr/share/wallpapers/Default

# Computer name. The early start-up image (initramfs) that comes with the
# base system carries Fedora's os-release, so a fresh system used to call
# itself "fedora". 90-initramfs.sh now rebuilds the initramfs with our
# os-release. Until a full start of the real image has confirmed that this
# alone is enough, systemd is also handed the default name on the kernel
# command line. A name chosen by the user (/etc/hostname) always wins.
install -d -m 0755 /usr/lib/bootc/kargs.d
cat >/usr/lib/bootc/kargs.d/20-linuxhint-hostname.toml <<'EOF'
# Default computer name until the user picks one. See docs/BRANDING.md.
kargs = ["systemd.set_credential=system.hostname:linuxhint"]
EOF

# Boot splash. Our own Plymouth theme is made the default, and the initramfs
# that shows it is rebuilt, in 90-initramfs.sh. The kernel arguments that
# switch the splash on are in 10-linuxhint-boot-splash.toml (from
# system_files). The stock spinner theme stays installed as a fallback; make
# sure it can never draw a leftover distributor logo.
rm -f /usr/share/plymouth/themes/spinner/watermark.png
[[ -s /usr/lib/bootc/kargs.d/10-linuxhint-boot-splash.toml ]] ||
    fail "missing /usr/lib/bootc/kargs.d/10-linuxhint-boot-splash.toml"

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
