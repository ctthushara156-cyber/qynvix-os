#!/usr/bin/env bash
# ==============================================================================
# QYNVIX OS — Laptop Suspend/Resume Hardware Recovery Hook
# ==============================================================================
# Runs automatically after waking from s2idle / deep suspend to verify that
# Wi-Fi and Bluetooth radios recover cleanly on quirky OEM ACPI tables.
# ==============================================================================
set -euo pipefail

PHASE="${1:-}"
if [ "${PHASE}" != "post" ]; then
  exit 0
fi

# Gently kick NetworkManager radio state if Wi-Fi is stuck in unavailable state
if command -v nmcli >/dev/null 2>&1; then
  WIFI_STATE="$(nmcli -t -f WIFI general 2>/dev/null || true)"
  if [ "${WIFI_STATE}" = "enabled" ]; then
    if nmcli -t -f TYPE,STATE device 2>/dev/null | grep -q '^wifi:unavailable$'; then
      logger -t qynvix-resume -- "Wi-Fi interface stuck unavailable after resume; refreshing NetworkManager radio..."
      nmcli radio wifi off || true
      sleep 0.5
      nmcli radio wifi on || true
    fi
  fi
fi
