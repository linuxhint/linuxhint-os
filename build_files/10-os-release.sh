#!/usr/bin/env bash
# Brand the OS identity. /etc/os-release is a symlink to this file.
# ID_LIKE=fedora keeps Fedora-aware tools (dnf, bootc-image-builder,
# Distrobox, Homebrew) working while the system identifies as LinuxHint OS.
set -euo pipefail

OS_RELEASE=/usr/lib/os-release

# shellcheck disable=SC1090
VERSION_ID="$(. "${OS_RELEASE}" && echo "${VERSION_ID}")"

set_kv() {
    local key="$1" value="$2"
    if grep -q "^${key}=" "${OS_RELEASE}"; then
        sed -i "s|^${key}=.*|${key}=${value}|" "${OS_RELEASE}"
    else
        echo "${key}=${value}" >>"${OS_RELEASE}"
    fi
}

set_kv NAME '"LinuxHint OS"'
set_kv ID 'linuxhint'
set_kv ID_LIKE 'fedora'
set_kv VERSION "\"${VERSION_ID} (Desktop)\""
set_kv PRETTY_NAME "\"LinuxHint OS Desktop ${VERSION_ID}\""
set_kv VARIANT '"Desktop"'
set_kv VARIANT_ID 'desktop'
set_kv DEFAULT_HOSTNAME '"linuxhint"'
set_kv HOME_URL '"https://linuxhint.com"'
set_kv DOCUMENTATION_URL '"https://github.com/linuxhint/linuxhint-os"'
set_kv SUPPORT_URL '"https://github.com/linuxhint/linuxhint-os/issues"'
set_kv BUG_REPORT_URL '"https://github.com/linuxhint/linuxhint-os/issues"'
set_kv IMAGE_ID '"linuxhint-os"'
set_kv IMAGE_VERSION "\"${IMAGE_VERSION}\""

# Do not send our users' bug reports to Fedora's trackers.
sed -i '/^REDHAT_/d; /^SUPPORT_END=/d' "${OS_RELEASE}"

echo "--- ${OS_RELEASE} ---"
cat "${OS_RELEASE}"
