#!/usr/bin/env bash
# Turn LinuxHint OS into the live system of the "Try or Install" ISO.
#
# The ISO starts the real desktop from the USB stick, without touching the
# PC's disk, and opens the installer. The installer is Fedora's current one
# (Anaconda with its step-by-step web interface) with our name, logo and
# colours. It copies the image stored inside the ISO to the disk, so
# installing needs no internet.
#
# Runs inside the container build of live/Containerfile, on top of the
# published image. PAYLOAD is the image to install, FOLLOW the image the
# installed PC follows for updates.
#
# The layout follows the one Aurora (also built on Fedora Kinoite) uses for
# its ISO: https://github.com/get-aurora-dev/iso
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
arch="$(uname -m)"
: "${PAYLOAD:?PAYLOAD is not set}" "${FOLLOW:?FOLLOW is not set}"
BRAND=/usr/share/linuxhint/branding

echo "live: installer payload ${PAYLOAD}, installed systems follow ${FOLLOW}"

# ---------------------------------------------------------------------------
# 1. The image to install, stored inside the live system
# ---------------------------------------------------------------------------
# /root is a link into /var on this system; the target must exist.
mkdir -p "$(realpath -m /root)"
podman pull "${PAYLOAD}"

# ---------------------------------------------------------------------------
# 2. Installer and live-boot packages
# ---------------------------------------------------------------------------
dnf5 -y install \
    dracut-live livesys-scripts \
    anaconda-live anaconda-webui pykickstart \
    libblockdev-btrfs libblockdev-lvm libblockdev-dm \
    desktop-file-utils rsync

# The installer's window is a small web view. Fedora's KDE media use
# "slitherer"; Firefox is the fallback.
if rpm -q slitherer >/dev/null 2>&1 || dnf5 -y install slitherer; then
    web_engine=slitherer
else
    rpm -q firefox >/dev/null 2>&1 || dnf5 -y install firefox
    web_engine=firefox
fi
echo "live: installer web view: ${web_engine}"

# Boot files the ISO builder needs.
if [[ "${arch}" == "x86_64" ]]; then
    dnf5 -y install grub2-efi-x64-cdboot
else
    dnf5 -y install grub2-efi-aa64-modules
fi

# ---------------------------------------------------------------------------
# 3. Early start-up image that can boot from the ISO
# ---------------------------------------------------------------------------
shopt -s nullglob
kernels=(/usr/lib/modules/*/vmlinuz)
shopt -u nullglob
[[ ${#kernels[@]} -eq 1 ]] || { echo "live: expected one kernel, found ${#kernels[@]}" >&2; exit 1; }
kver="$(basename "$(dirname "${kernels[0]}")")"
DRACUT_NO_XATTR=1 dracut -v --force --zstd --reproducible --no-hostonly \
    --add "dmsquash-live dmsquash-live-autooverlay" \
    "/usr/lib/modules/${kver}/initramfs.img" "${kver}"
modules="$(lsinitrd -m "/usr/lib/modules/${kver}/initramfs.img")"
grep -q 'dmsquash-live' <<<"${modules}" ||
    { echo "live: the initramfs cannot boot a live system" >&2; exit 1; }

# ---------------------------------------------------------------------------
# 4. Live session: automatic login as a temporary user
# ---------------------------------------------------------------------------
sed -i "s/^livesys_session=.*/livesys_session=kde/" /etc/sysconfig/livesys
systemctl enable livesys.service livesys-late.service
echo "live: session scripts available: $(find /usr/libexec/livesys/sessions.d -type f -printf '%f ' 2>/dev/null)"

# ---------------------------------------------------------------------------
# 5. Switch off what only makes sense on an installed PC
# ---------------------------------------------------------------------------
# Updates, automatic rollback and signature set-up act on the installed
# system; on a USB stick they would fail or restart the PC.
systemctl disable \
    bootc-fetch-apply-updates.timer \
    greenboot-healthcheck.service \
    greenboot-set-rollback-trigger.service \
    linuxhint-enforce-signatures.service \
    linuxhint-flatpak-setup.service \
    linuxhint-first-boot.service
systemctl --global disable linuxhint-update-notify.timer || true

# No account wizard and no welcome tour in the live session; the installer
# opens instead (step 7).
touch /etc/plasma-setup-done
rm -f /etc/xdg/autostart/org.linuxhint.*.desktop

# No password-wallet question for the temporary user.
cat >>/etc/xdg/kwalletrc <<'EOF'
[Wallet]
Enabled=false
EOF

# The installer mounts the target disk under /mnt, which must be a real
# folder, and reads the system name from this file.
# shellcheck disable=SC2114
rm -rf /mnt
mkdir -m 0755 /mnt
# shellcheck source=/dev/null
. /usr/lib/os-release
echo "LinuxHint OS release ${VERSION_ID}" >/etc/system-release

# ---------------------------------------------------------------------------
# 6. Installer settings, name, logo and colours
# ---------------------------------------------------------------------------
mkdir -p /etc/anaconda/profile.d
sed "s/@WEB_ENGINE@/${web_engine}/" "${here}/linuxhint.conf" >/etc/anaconda/profile.d/linuxhint.conf

# The installer's title shows "name version"; the name alone reads better.
sed -i 's/ANACONDA_PRODUCTVERSION=.*/ANACONDA_PRODUCTVERSION=""/' /usr/bin/liveinst /usr/sbin/liveinst 2>/dev/null || true

# The web interface takes its look from the "fedora" branding folder.
branding=/usr/share/cockpit/branding/fedora
mkdir -p "${branding}"
cp "${here}/branding.css" "${branding}/branding.css"
magick "${BRAND}/linuxhint-logo-full-white.png" -trim +repage -resize 450x160 "${branding}/logo.png"
# For the build log: the stylesheets ours builds on.
head -n 60 /usr/share/cockpit/branding/*/*.css /usr/share/anaconda/webui-branding/*.css 2>/dev/null || true
rpm -qf /usr/share/cockpit/branding/fedora 2>/dev/null || true
find /usr/share/cockpit/branding /usr/share/cockpit/anaconda-webui -maxdepth 2 -name "*.css" 2>/dev/null
if [[ -d /usr/share/cockpit/branding/default ]]; then
    mkdir -p /usr/share/cockpit/branding/linuxhint
    cp "${branding}/branding.css" "${branding}/logo.png" /usr/share/cockpit/branding/linuxhint/
fi

# What to install: the image stored in step 1. Afterwards the PC follows
# FOLLOW for updates. The extra boot option keeps disk compression on
# (https://bugzilla.redhat.com/show_bug.cgi?id=2332319).
cat >>/usr/share/anaconda/interactive-defaults.ks <<EOF
bootc --source-imgref=containers-storage:${PAYLOAD} --target-imgref=${FOLLOW}
bootloader --append "rootflags=compress=zstd:1"
EOF
ksvalidator /usr/share/anaconda/interactive-defaults.ks

# ---------------------------------------------------------------------------
# 7. "Install LinuxHint OS": in the menu, on the desktop, opened at login
# ---------------------------------------------------------------------------
launcher=/usr/share/applications/liveinst.desktop
desktop-file-edit \
    --set-name="Install LinuxHint OS" \
    --set-comment="Put LinuxHint OS on this computer" \
    --set-icon="${BRAND}/linuxhint-icon.png" \
    --set-key=StartupWMClass --set-value="${web_engine}" \
    "${launcher}"
sed -i -E '/^(Name|GenericName|Comment)\[[^]]+\]=/d' "${launcher}"
cp "${launcher}" /etc/xdg/autostart/linuxhint-install.desktop
cat "${launcher}"

# ---------------------------------------------------------------------------
# 8. Boot files and boot menu for the ISO builder
# ---------------------------------------------------------------------------
mkdir -p /boot/efi
cp -a /usr/lib/efi/*/*/EFI /boot/efi/
mkdir -p /usr/lib/bootc-image-builder
cp "${here}/iso.yaml" /usr/lib/bootc-image-builder/iso.yaml

# The firmware starts shim, which starts the "fallback" program when it
# finds no boot loader next to it. Put the boot loader there, so the menu
# appears instead of a tool that edits the PC's boot entries.
if [[ "${arch}" == "x86_64" ]]; then
    cp -v /boot/efi/EFI/fedora/grubx64.efi /boot/efi/EFI/BOOT/fbx64.efi
else
    cp -v /boot/efi/EFI/fedora/grubaa64.efi /boot/efi/EFI/BOOT/fbaa64.efi
fi
find /boot/efi -type f | sort

# ---------------------------------------------------------------------------
# 9. Room to work: the live system runs from memory
# ---------------------------------------------------------------------------
rm -f /etc/localtime
systemd-firstboot --timezone UTC
mkdir -p /var/tmp
cat >/etc/systemd/system/var-tmp.mount <<'EOF'
[Unit]
Description=Larger temporary space on the live system

[Mount]
What=tmpfs
Where=/var/tmp
Type=tmpfs
Options=size=50%,nr_inodes=1m

[Install]
WantedBy=local-fs.target
EOF
systemctl enable var-tmp.mount

dnf5 clean all
echo "live: done"
