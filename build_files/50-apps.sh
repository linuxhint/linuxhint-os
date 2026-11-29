#!/usr/bin/env bash
# App sources. Apps come from Flathub through the App Store.
set -euo pipefail

chmod 0755 /usr/libexec/linuxhint/flatpak-setup
systemctl enable linuxhint-flatpak-setup.service
