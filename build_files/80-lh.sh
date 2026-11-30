#!/usr/bin/env bash
# The `lh` helper command and the tools it drives.
set -euo pipefail

# git is needed by Homebrew (`lh dev`); distrobox by `lh box`.
dnf5 install -y git distrobox

install -D -m 0755 "${CTX}/lh/lh" /usr/bin/lh
install -D -m 0644 "${CTX}/lh/tips.txt" /usr/share/linuxhint/tips.txt
# zz- so it loads after PackageKit's snippet and our "command not found"
# message (which suggests `lh install`) is the one users see.
install -D -m 0644 "${CTX}/lh/shell/linuxhint.sh" /etc/profile.d/zz-linuxhint.sh
install -D -m 0644 "${CTX}/lh/completions/lh.bash" /usr/share/bash-completion/completions/lh

lh version
