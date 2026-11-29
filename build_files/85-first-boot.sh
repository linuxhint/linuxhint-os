#!/usr/bin/env bash
# First-boot account wizard (Plasma Setup): make it say LinuxHint OS, give it
# our background, and skip it when an account already exists.
set -euo pipefail

chmod 0755 /usr/libexec/linuxhint/first-boot-skip-wizard
systemctl enable linuxhint-first-boot.service

# --- Background -------------------------------------------------------------
# The wizard looks for the "Next" wallpaper by fixed file names. That package
# is not in the image, so provide the same names with our login background.
NEXT=/usr/share/wallpapers/Next/contents
if [[ ! -e /usr/share/wallpapers/Next ]]; then
    source_image="$(find /usr/share/wallpapers/LinuxHintLogin/contents/images -name '*.png' 2>/dev/null | sort -V | tail -n 1)"
    if [[ -n "${source_image}" ]]; then
        mkdir -p "${NEXT}/images" "${NEXT}/images_dark"
        magick "${source_image}" -resize 2560x1440^ -gravity center -extent 2560x1440 "${NEXT}/images/5120x2880.png"
        magick "${source_image}" -resize 1440x2960^ -gravity center -extent 1440x2960 "${NEXT}/images/1440x2960.png"
        ln -s ../images/5120x2880.png "${NEXT}/images_dark/5120x2880.png"
        ln -s ../images/1440x2960.png "${NEXT}/images_dark/1440x2960.png"
    else
        echo "85-first-boot: no login wallpaper found, wizard keeps its plain background"
    fi
fi

# --- Headline ---------------------------------------------------------------
# This Plasma version has "Welcome to Plasma Desktop" built into the wizard
# with no setting to change it (newer versions drop the line). Replace the
# product name in place, same length, in the compiled text table. If the
# text is not found (for example after a Plasma update) nothing is changed
# and the build carries on.
python3 - <<'PY'
import subprocess

OLD = "<b>Plasma Desktop</b>"
NEW = "<b>LinuxHint OS</b>  "   # same length; trailing spaces are not shown
assert len(OLD) == len(NEW)

files = subprocess.run(["rpm", "-ql", "plasma-setup"], capture_output=True, text=True).stdout.split()
patched = 0
for path in files:
    try:
        with open(path, "rb") as handle:
            data = handle.read()
    except (IsADirectoryError, FileNotFoundError, PermissionError):
        continue
    if not data.startswith(b"\x7fELF"):
        continue
    new = data
    for encoding in ("utf-16-le", "utf-8"):
        new = new.replace(OLD.encode(encoding), NEW.encode(encoding))
    if new != data:
        with open(path, "wb") as handle:
            handle.write(new)
        patched += 1
        print(f"85-first-boot: wizard headline set to LinuxHint OS in {path}")
if not patched:
    print("85-first-boot: wizard headline text not found, left as shipped")
PY
