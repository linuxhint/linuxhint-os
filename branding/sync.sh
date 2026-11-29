#!/usr/bin/env bash
# Copy the brand sources in this folder into the image tree.
#
#   branding/sync.sh          copy
#   branding/sync.sh --check  only report files that differ (exit 1 if any)
#
# The image build reads brand files from
# system_files/usr/share/linuxhint/branding/ and makes every icon, logo and
# wallpaper from them (build_files/60-desktop.sh). See docs/BRANDING.md.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
dest="${here}/../system_files/usr/share/linuxhint/branding"
status=0

mkdir -p "${dest}"
for file in "${here}"/logo/* "${here}"/wallpapers/*; do
    case "${file}" in
        *.svg | *.png | *.jpg) ;;
        *) continue ;;
    esac
    name="$(basename "${file}")"
    if [[ "${1:-}" == "--check" ]]; then
        if ! cmp -s "${file}" "${dest}/${name}"; then
            echo "differs: ${name}"
            status=1
        fi
    else
        cp "${file}" "${dest}/${name}"
        echo "copied ${name}"
    fi
done
exit "${status}"
