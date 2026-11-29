#!/usr/bin/env bash
# Updates that cannot break the system:
#   * new images are downloaded in the background and applied on restart
#   * after an update, health checks run at boot; if they fail three times
#     the system goes back to the previous image by itself (greenboot)
set -euo pipefail

# greenboot only. Its optional "default health checks" package fails the
# boot when DNS is unreachable, which is wrong for a laptop with no Wi-Fi.
# Our own checks live in /usr/lib/greenboot/check (see system_files/).
dnf5 install -y greenboot

chmod 0755 /usr/lib/greenboot/check/required.d/*.sh /usr/lib/greenboot/check/wanted.d/*.sh

systemctl enable \
    greenboot-healthcheck.service \
    greenboot-set-rollback-trigger.service \
    bootc-fetch-apply-updates.timer
