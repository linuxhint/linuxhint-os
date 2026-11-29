#!/usr/bin/env bash
# Hardware support, with old office equipment in mind. Modern printers and
# scanners work "driverless"; the packages below add the classic drivers for
# models that are ten or twenty years old.
set -euo pipefail

PRINTERS=(
    cups cups-filters cups-pdf system-config-printer
    ipp-usb                 # USB printers that speak IPP (most since ~2010)
    gutenprint gutenprint-cups   # Canon, Epson, Lexmark, Sony and many more
    hplip                   # HP printers and all-in-ones
    foomatic foomatic-db foomatic-db-ppds   # big database of older models
    splix                   # Samsung and Xerox lasers (SPL)
    printer-driver-brlaser  # Brother lasers
    ptouch-driver           # Brother label printers
    c2esp                   # Kodak all-in-ones
    pnm2ppa                 # old HP DeskJet "PPA" models
)

SCANNERS=(
    sane-backends
    sane-backends-drivers-scanners
    sane-backends-drivers-cameras
    sane-airscan            # driverless network and USB scanners
    skanpage                # simple scanning app
)

FIRMWARE_AND_DEVICES=(
    linux-firmware alsa-sof-firmware
    b43-fwcutter b43-openfwwf      # older Broadcom Wi-Fi
    usb_modeswitch ModemManager    # USB mobile broadband sticks
    fwupd                          # firmware updates from the maker
    bluez
)

STORAGE_AND_NETWORK=(
    ntfs-3g exfatprogs             # Windows-formatted disks and USB sticks
    cifs-utils samba-client        # Windows file shares
    nss-mdns avahi                 # find printers and PCs on the local network
)

dnf5 install -y \
    "${PRINTERS[@]}" "${SCANNERS[@]}" \
    "${FIRMWARE_AND_DEVICES[@]}" "${STORAGE_AND_NETWORK[@]}"

# Fail the build if a core piece is missing on this architecture.
rpm -q cups gutenprint hplip foomatic-db-ppds sane-backends sane-airscan ipp-usb >/dev/null

systemctl enable cups.socket avahi-daemon.socket
