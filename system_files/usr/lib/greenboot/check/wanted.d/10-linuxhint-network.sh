#!/usr/bin/env bash
# WANTED health check (a failure is logged but never causes a rollback):
# the network service is running. Being offline is normal for a laptop.
systemctl is-active -q NetworkManager.service
