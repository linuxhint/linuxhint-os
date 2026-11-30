#!/usr/bin/env bash
# Boot splash, and the early start-up image (initramfs) that shows it.
#
# The first thing on screen after the PC maker's logo is drawn by Plymouth
# from the initramfs. The initramfs that comes with the base system was
# built by Fedora, so it shows Fedora's splash and carries Fedora's
# os-release. This script makes our "linuxhint" Plymouth theme the default
# and builds the initramfs again, so that it contains our theme and our
# os-release.
#
# It must run after every script that installs packages or changes
# /usr/lib/os-release, which is why it is numbered 90.
#
# The dracut call is the one Universal Blue uses for its Fedora bootc images:
#   https://github.com/ublue-os/main/blob/main/build_files/initramfs.sh
# and the short-lived edit of os-release around it comes from Aurora, which
# is built on the same Kinoite base as we are:
#   https://github.com/ublue-os/aurora/blob/main/build_scripts/base/19-initramfs.sh
#
# A broken initramfs means a system that does not start, so the result is
# checked at the end and the build stops if anything is missing.
# See "Boot splash" in docs/BRANDING.md.
set -euo pipefail

THEME=linuxhint
THEME_DIR="/usr/share/plymouth/themes/${THEME}"
OS_RELEASE=/usr/lib/os-release

fail() {
    echo "90-initramfs: $*" >&2
    exit 1
}

# ---------------------------------------------------------------------------
# 1. The theme and the Plymouth plugin that plays it
# ---------------------------------------------------------------------------

for part in "${THEME}.plymouth" "${THEME}.script" glow.png \
    mark-s.png mark-m.png mark-l.png lit-s.png lit-m.png lit-l.png \
    entry.png bullet.png progress-track.png progress-bar.png; do
    [[ -s "${THEME_DIR}/${part}" ]] || fail "missing ${THEME_DIR}/${part}"
done

# Our theme is a Plymouth "script" theme. The plugin is a 140 kB package
# that needs nothing beyond Plymouth itself.
if ! rpm -q plymouth-plugin-script >/dev/null 2>&1; then
    dnf5 -y install plymouth-plugin-script
fi
plugin_dir="$(plymouth --get-splash-plugin-path)"
[[ -f "${plugin_dir}/script.so" ]] || fail "the Plymouth script plugin is missing from ${plugin_dir}"

# Writes Theme=linuxhint to /etc/plymouth/plymouthd.conf, the file both
# plymouthd and the dracut module read before the distribution defaults in
# /usr/share/plymouth/plymouthd.defaults.
plymouth-set-default-theme "${THEME}"
[[ "$(plymouth-set-default-theme)" == "${THEME}" ]] || fail "could not make ${THEME} the default Plymouth theme"

# ---------------------------------------------------------------------------
# 2. Build the initramfs
# ---------------------------------------------------------------------------

# Exactly one kernel is expected in an image.
shopt -s nullglob
kernels=(/usr/lib/modules/*/vmlinuz)
shopt -u nullglob
[[ ${#kernels[@]} -eq 1 ]] || fail "expected one kernel in /usr/lib/modules, found ${#kernels[@]}: ${kernels[*]:-none}"
KVER="$(basename "$(dirname "${kernels[0]}")")"
INITRAMFS="/usr/lib/modules/${KVER}/initramfs.img"
echo "90-initramfs: kernel ${KVER}"

# The dracut modules of the initramfs that came with the base system. The
# new one must contain every one of them.
# modules_of FILE: one module name per line.
modules_of() {
    lsinitrd -m "$1" | sed -n '/^dracut modules:$/,/^=\{8,\}$/p' | sed '1d;$d' | sort -u
}
stock_modules=""
if [[ -s "${INITRAMFS}" ]]; then
    stock_modules="$(modules_of "${INITRAMFS}")"
    echo "90-initramfs: the stock initramfs has $(wc -w <<<"${stock_modules}") dracut modules"
else
    echo "90-initramfs: no stock initramfs to compare with"
fi

grep -qx 'ID=linuxhint' "${OS_RELEASE}" || fail "${OS_RELEASE} is not ours yet (10-os-release.sh must run first)"

# dracut copies os-release into the initramfs. Lines that change with every
# build are left out of that copy, so that an unchanged kernel gives an
# unchanged initramfs and updates do not download it again each time.
saved_os_release="$(mktemp --tmpdir os-release-XXXXXXXXXX)"
cp "${OS_RELEASE}" "${saved_os_release}"
restore_os_release() {
    if [[ -s "${saved_os_release}" ]]; then
        # cp keeps the owner, mode and label of the file that is there.
        cp "${saved_os_release}" "${OS_RELEASE}"
        rm -f "${saved_os_release}"
    fi
}
trap restore_os_release EXIT
sed -Ei -e '/^((OSTREE_)?(IMAGE_)?VERSION|PRETTY_NAME|BUILD_ID)=/d' "${OS_RELEASE}"

# A container build cannot store extended attributes on the files dracut
# stages, and does not need them.
export DRACUT_NO_XATTR=1
/usr/bin/dracut --no-hostonly --kver "${KVER}" --reproducible -v --add ostree -f "${INITRAMFS}"
chmod 0600 "${INITRAMFS}"

restore_os_release
trap - EXIT

# ---------------------------------------------------------------------------
# 3. Check the result
# ---------------------------------------------------------------------------

listing="$(mktemp --tmpdir initramfs-list-XXXXXXXXXX)"
lsinitrd "${INITRAMFS}" >"${listing}"

# need PATTERN WHAT
need() {
    grep -Eq "$1" "${listing}" || fail "the new initramfs has no $2 (looked for $1)"
}
need ' usr/lib/systemd/systemd$' 'systemd'
need ' usr/lib/ostree/ostree-prepare-root$' 'ostree root setup (ostree-prepare-root)'
need ' usr/s?bin/plymouthd$' 'Plymouth daemon'
need ' usr/lib(64)?/plymouth/script\.so$' 'Plymouth script plugin'
need ' usr/lib(64)?/plymouth/renderers/drm\.so$' 'Plymouth graphics renderer'
need " usr/share/plymouth/themes/${THEME}/${THEME}\\.plymouth\$" 'theme description'
need " usr/share/plymouth/themes/${THEME}/${THEME}\\.script\$" 'theme script'
need " usr/share/plymouth/themes/${THEME}/mark-m\\.png\$" 'theme pictures'
need " usr/share/plymouth/themes/${THEME}/glow\\.png\$" 'theme pictures'
need ' usr/lib/modules/[^/]+/kernel/' 'kernel modules'
rm -f "${listing}"

lsinitrd -f etc/plymouth/plymouthd.conf "${INITRAMFS}" | grep -qx "Theme=${THEME}" ||
    fail "the initramfs does not use the ${THEME} theme"
new_modules="$(modules_of "${INITRAMFS}")"
for module in systemd ostree plymouth ${stock_modules}; do
    grep -qxF "${module}" <<<"${new_modules}" ||
        fail "dracut module '${module}' is missing from the new initramfs"
done
# The base system asks for these in /usr/lib/dracut/dracut.conf.d when it
# has them; without bootc's own module a bootc system cannot find its root.
for module in bootc tpm2-tss; do
    if compgen -G "/usr/lib/dracut/modules.d/*${module}" >/dev/null; then
        grep -qxF "${module}" <<<"${new_modules}" ||
            fail "dracut module '${module}' is installed but missing from the new initramfs"
    fi
done
echo "90-initramfs: dracut modules: $(tr '\n' ' ' <<<"${new_modules}")"

# dracut stores its copy of os-release as initrd-release.
lsinitrd -f usr/lib/initrd-release "${INITRAMFS}" | grep -qx 'ID=linuxhint' ||
    fail "the initramfs does not carry our os-release"

# The image must still have the full os-release.
grep -q '^PRETTY_NAME=' "${OS_RELEASE}" || fail "${OS_RELEASE} was not restored"

size="$(stat -c %s "${INITRAMFS}")"
[[ "${size}" -gt 20000000 ]] || fail "the new initramfs is only ${size} bytes"

echo "90-initramfs: ${INITRAMFS} rebuilt, $((size / 1024 / 1024)) MB, theme ${THEME}"
sha256sum "${INITRAMFS}"
