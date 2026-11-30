#!/usr/bin/env bash
# Copy the brand sources in this folder into the image tree.
#
#   branding/sync.sh          copy, and remove copies whose source is gone
#   branding/sync.sh --check  only report differences (exit 1 if any)
#
# The image build reads brand files from
# system_files/usr/share/linuxhint/branding/ and makes every icon, logo and
# wallpaper from them (build_files/60-desktop.sh). See docs/BRANDING.md.
#
# branding/make-assets.sh runs this at its end.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
dest="${here}/../system_files/usr/share/linuxhint/branding"
check=0
[[ "${1:-}" == "--check" ]] && check=1
status=0

is_brand_file() {
    case "$1" in
        *.svg | *.png | *.jpg | *.sh) return 0 ;;
        *) return 1 ;;
    esac
}

# same A B: true when both files exist and have the same content. Uses
# cksum, which every system has (a bare container may lack cmp).
same() {
    [[ -f "$1" && -f "$2" ]] || return 1
    [[ "$(cksum <"$1")" == "$(cksum <"$2")" ]]
}

mkdir -p "${dest}"
names=()
for file in "${here}"/logo/* "${here}"/wallpapers/*; do
    [[ -f "${file}" ]] || continue
    is_brand_file "${file}" || continue
    name="$(basename "${file}")"
    names+=("${name}")
    if same "${file}" "${dest}/${name}"; then
        continue
    fi
    if [[ "${check}" -eq 1 ]]; then
        echo "differs: ${name}"
        status=1
    else
        cp "${file}" "${dest}/${name}"
        echo "copied ${name}"
    fi
done

# Copies that no longer have a source.
for file in "${dest}"/*; do
    [[ -f "${file}" ]] || continue
    is_brand_file "${file}" || continue
    name="$(basename "${file}")"
    for known in "${names[@]}"; do
        [[ "${known}" == "${name}" ]] && continue 2
    done
    if [[ "${check}" -eq 1 ]]; then
        echo "stale: ${name}"
        status=1
    else
        rm -f "${file}"
        echo "removed ${name}"
    fi
done
exit "${status}"
