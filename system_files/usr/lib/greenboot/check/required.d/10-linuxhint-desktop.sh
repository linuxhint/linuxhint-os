#!/usr/bin/env bash
# REQUIRED health check: the login screen must come up and stay up.
# If this fails after an update, greenboot restarts, and after three failed
# attempts the system returns to the previous version automatically.
set -u

if ! systemctl is-enabled -q display-manager.service 2>/dev/null; then
    echo "No login screen service is enabled, nothing to check."
    exit 0
fi

deadline=$((SECONDS + 180))
stable=0
while ((SECONDS < deadline)); do
    if systemctl is-active -q display-manager.service; then
        stable=$((stable + 1))
        # Up for 10 seconds in a row: not crash-looping.
        if ((stable >= 5)); then
            echo "Login screen is running."
            exit 0
        fi
    else
        stable=0
    fi
    sleep 2
done

echo "The login screen (display-manager.service) did not come up."
systemctl status display-manager.service --no-pager 2>&1 | tail -n 20
exit 1
