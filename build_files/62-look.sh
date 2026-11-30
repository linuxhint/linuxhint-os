#!/usr/bin/env bash
# The look of the desktop: fonts, icons, colours.
#
# 60-desktop.sh puts the logo, wallpapers and layouts in place. This script
# adds what makes the rest look like one piece: the Inter typeface, the
# Papirus icon set with folders in the orange of the logo, and our own light
# and dark colour schemes (files in system_files/). See docs/BRANDING.md.
set -euo pipefail

fail() {
    echo "62-look: $*" >&2
    exit 1
}

# ---------------------------------------------------------------------------
# 1. Fonts and icons
# ---------------------------------------------------------------------------
dnf5 -y install rsms-inter-fonts jetbrains-mono-fonts papirus-icon-theme

fc-cache -f
families="$(fc-list : family | tr ',' '\n' | sort -u)"
for family in "Inter" "JetBrains Mono"; do
    grep -qxF "${family}" <<<"${families}" ||
        fail "font family '${family}' is not installed under that name"
done
grep -q '^font=Inter,' /etc/xdg/kdeglobals || fail "/etc/xdg/kdeglobals does not set the Inter font"

# ---------------------------------------------------------------------------
# 2. Orange folders
# ---------------------------------------------------------------------------
# In Papirus every folder icon is a link to a coloured picture, blue as
# shipped (folder.svg -> folder-blue.svg). Point the links at the orange
# pictures instead; that is what the "papirus-folders" tool does.
COLOUR=orange
relinked=0
while IFS= read -r -d '' link; do
    target="$(readlink "${link}")"
    case "${target}" in
        *-blue.svg | *-blue-*.svg) ;;
        *) continue ;;
    esac
    wanted="${target/-blue/-${COLOUR}}"
    if [[ -e "$(dirname "${link}")/${wanted}" ]]; then
        ln -sfn "${wanted}" "${link}"
        relinked=$((relinked + 1))
    fi
done < <(find /usr/share/icons/Papirus -path '*/places/*' -type l -print0)
[[ "${relinked}" -gt 100 ]] || fail "only ${relinked} Papirus folder icons were switched to ${COLOUR}"
echo "62-look: ${relinked} folder icons now ${COLOUR}"

# The file manager's own icon is a blue folder in Papirus. Use the same
# orange folder for it, so the bar at the bottom matches the windows.
for dir in /usr/share/icons/Papirus/*/apps; do
    folder="../places/folder-${COLOUR}.svg"
    [[ -e "${dir}/${folder}" ]] || continue
    for name in system-file-manager org.kde.dolphin; do
        ln -sfn "${folder}" "${dir}/${name}.svg"
    done
done
for theme in Papirus Papirus-Dark Papirus-Light; do
    [[ -d "/usr/share/icons/${theme}" ]] && gtk-update-icon-cache -q -f "/usr/share/icons/${theme}" 2>/dev/null || true
done

# ---------------------------------------------------------------------------
# 3. Colour schemes, terminal profile and window style from system_files
# ---------------------------------------------------------------------------
for file in \
    /usr/share/color-schemes/LinuxHintLight.colors \
    /usr/share/color-schemes/LinuxHintDark.colors \
    /usr/share/konsole/LinuxHint.profile \
    /usr/share/konsole/LinuxHint.colorscheme \
    /etc/xdg/konsolerc /etc/xdg/breezerc /etc/xdg/kwinrc \
    /etc/fonts/conf.d/48-linuxhint-fonts.conf; do
    [[ -s "${file}" ]] || fail "missing ${file}"
done
[[ -d /usr/share/icons/Papirus-Dark ]] || fail "Papirus-Dark icons are missing"

THEMES=/usr/share/plasma/look-and-feel
grep -qx 'ColorScheme=LinuxHintLight' "${THEMES}/org.linuxhint.desktop/contents/defaults" || fail "the light look does not use our colours"
grep -qx 'ColorScheme=LinuxHintDark' "${THEMES}/org.linuxhint.dark.desktop/contents/defaults" || fail "the dark look does not use our colours"

# What a program gets when it asks for "sans-serif" and "monospace".
echo "62-look: sans-serif -> $(fc-match sans-serif family), monospace -> $(fc-match monospace family)"
fc-match sans-serif family | grep -q '^Inter' || fail "sans-serif does not resolve to Inter"
