#!/usr/bin/env bash
# First-run Welcome, the Updates app and the "update is ready" message.
# The files themselves come from system_files/. This script sets them up in
# the image and stops the build if something they rely on is missing.
# See docs/WELCOME.md.
set -euo pipefail

LIBEXEC=/usr/libexec/linuxhint
PAGES=/usr/share/plasma/plasma-welcome/extra-pages

chmod 0755 "${LIBEXEC}"/welcome-* "${LIBEXEC}"/updates-* "${LIBEXEC}"/apps-*

# --- Programs the helpers call --------------------------------------------
# Everything here is normally part of Fedora Kinoite already. Install the
# two small ones if a future base image drops them; anything else missing
# is a real problem, so the build fails.
declare -A PACKAGE_FOR=(
    [kdialog]=kdialog
    [notify-send]=libnotify
)
to_install=()
for program in "${!PACKAGE_FOR[@]}"; do
    command -v "${program}" >/dev/null || to_install+=("${PACKAGE_FOR[${program}]}")
done
if ((${#to_install[@]} > 0)); then
    dnf5 install -y "${to_install[@]}"
fi

# (lh is needed too, and is installed later by 80-lh.sh.)
missing=()
for program in kdialog notify-send pkexec busctl systemd-run flock setsid timeout curl python3 \
    flatpak bootc konsole plasma-welcome plasma-apply-lookandfeel kreadconfig6; do
    command -v "${program}" >/dev/null || missing+=("${program}")
done
if ((${#missing[@]} > 0)); then
    echo "70-welcome: these programs are needed but missing from the image: ${missing[*]}" >&2
    exit 1
fi

# --- Plasma's Welcome app --------------------------------------------------
# 60-desktop.sh has already removed Fedora's own extra page. Whatever else
# turns up in the folder would be shown to every new user, so stop if there
# is anything we did not put there.
# Only our pages may be in the folder: every file there becomes a page.
our_pages=(01-ChooseLayout.qml 02-SetUpApps.qml 03-ComingFromWindows.qml 04-UpdatesAndSafety.qml)
for page in "${PAGES}"/*; do
    if [[ " ${our_pages[*]} " != *" ${page##*/} "* ]]; then
        echo "70-welcome: unexpected file in ${PAGES}: ${page##*/}" >&2
        exit 1
    fi
done
for page in "${our_pages[@]}"; do
    if [[ ! -r "${PAGES}/${page}" ]]; then
        echo "70-welcome: the Welcome page ${page} is missing" >&2
        exit 1
    fi
done

# Plasma starts its Welcome app at first login with all of its own pages
# (a tour of Plasma features, a usage-statistics question, a donation page)
# before ours. Our launcher shows a shorter set instead, so tell Plasma's
# launcher that it has nothing to do: with a "last seen version" present it
# stays quiet, and ShowUpdatePage=false also stops the "what is new in
# Plasma" window after an upgrade. These are per-user defaults; nothing in
# the home folder is touched.
install -d /etc/xdg
cat >/etc/xdg/plasma-welcomerc <<'EOF'
[General]
LastSeenVersion=6.0.0
ShowUpdatePage=false
EOF

# One "Welcome" in the start menu: ours. Plasma's entry would open the long
# version again.
kde_welcome=/usr/share/applications/org.kde.plasma-welcome.desktop
if [[ -f "${kde_welcome}" ]] && ! grep -q '^NoDisplay=true' "${kde_welcome}"; then
    sed -i '/^\[Desktop Entry\]/a NoDisplay=true' "${kde_welcome}"
fi

# The layout page switches between these four global themes.
for theme in org.linuxhint.desktop org.linuxhint.dark.desktop \
    org.linuxhint.mac.desktop org.linuxhint.macdark.desktop; do
    if [[ ! -s "/usr/share/plasma/look-and-feel/${theme}/metadata.json" ]]; then
        echo "70-welcome: the global theme ${theme} is missing" >&2
        exit 1
    fi
done

# --- Updates inside Settings -----------------------------------------------
# Settings lists outside programs from this folder, and its search box reads
# their keywords.
install -D -m 0644 /usr/share/linuxhint/welcome/settings-updates.desktop \
    /usr/share/plasma/systemsettings/externalmodules/org.linuxhint.updates.desktop

# --- "Update is ready" message for every user ------------------------------
# A link in /usr instead of `systemctl --global enable`, which would write
# to /etc and could then drift from the image.
install -d /usr/lib/systemd/user/graphical-session.target.wants
ln -sf ../linuxhint-update-notify.timer \
    /usr/lib/systemd/user/graphical-session.target.wants/linuxhint-update-notify.timer

# --- Checks ------------------------------------------------------------------
"${LIBEXEC}/apps-install-profile" --check

if command -v desktop-file-validate >/dev/null; then
    desktop-file-validate \
        /usr/share/applications/org.linuxhint.updates.desktop \
        /usr/share/applications/org.linuxhint.welcome.desktop \
        /etc/xdg/autostart/org.linuxhint.welcome.desktop
fi

if command -v xmllint >/dev/null && [[ -r /usr/share/polkit-1/policyconfig-1.dtd ]]; then
    for policy in /usr/share/polkit-1/actions/org.linuxhint.*.policy; do
        # Quiet unless it fails: xmllint grumbles that it may not fetch the
        # DTD named inside the file, which is exactly what --nonet asks for.
        if ! xmllint --noout --nonet --dtdvalid /usr/share/polkit-1/policyconfig-1.dtd "${policy}" 2>/dev/null; then
            xmllint --noout --nonet --dtdvalid /usr/share/polkit-1/policyconfig-1.dtd "${policy}" || true
            echo "70-welcome: ${policy} is not a valid polkit policy file" >&2
            exit 1
        fi
    done
fi

# systemd-analyze prints a line for anything it does not like in a unit,
# even when it exits with 0. Other units' problems are not ours to judge.
if command -v systemd-analyze >/dev/null; then
    unit_run="$(mktemp -d)"
    unit_report="$(XDG_RUNTIME_DIR="${unit_run}" systemd-analyze verify --user \
        /usr/lib/systemd/user/linuxhint-update-notify.timer \
        /usr/lib/systemd/user/linuxhint-update-notify.service 2>&1 |
        grep 'linuxhint-update-notify' || true)"
    rm -rf "${unit_run}"
    if [[ -n "${unit_report}" ]]; then
        echo "70-welcome: systemd does not accept the update message units:" >&2
        echo "${unit_report}" >&2
        exit 1
    fi
fi

# Every helper named in a desktop file, unit or polkit action must exist.
while IFS= read -r helper; do
    if [[ ! -x "${helper}" ]]; then
        echo "70-welcome: ${helper} is referenced but missing or not executable" >&2
        exit 1
    fi
done < <(grep -h -o '/usr/libexec/linuxhint/[a-z-]*' \
    /usr/share/applications/org.linuxhint.*.desktop \
    /etc/xdg/autostart/org.linuxhint.*.desktop \
    /usr/lib/systemd/user/linuxhint-update-notify.service \
    /usr/share/polkit-1/actions/org.linuxhint.*.policy \
    /usr/share/plasma/systemsettings/externalmodules/org.linuxhint.updates.desktop \
    "${PAGES}"/*.qml | sort -u)

# Fedora's welcome package used to own the greeting file, so removing that
# package (60-desktop.sh) deletes our copy with it. Put ours back and make
# sure it is the one in the image.
INTRO=/usr/share/plasma/plasma-welcome/intro-customization.desktop
install -D -m 0644 "${CTX}/system_files${INTRO}" "${INTRO}"
if ! grep -q 'LinuxHint OS' "${INTRO}"; then
    echo "70-welcome: ${INTRO} is not ours" >&2
    exit 1
fi

echo "70-welcome: Welcome pages, Updates app and update message are set up."
