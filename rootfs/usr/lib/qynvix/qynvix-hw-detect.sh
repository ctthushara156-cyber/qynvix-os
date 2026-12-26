#!/usr/bin/env bash
# ==============================================================================
# QYNVIX Auto-Hardware & Driver Enablement Engine (Phase 2 Universal Edition)
# ==============================================================================
# Runs safely on boot (idempotent) to:
#   1. Inventory laptop CPU, GPU, VA-API hardware decode, Wi-Fi, Bluetooth,
#      Audio DSP/SOF, and OEM ACPI capabilities
#   2. Activate vendor-specific thermal/power daemons (Intel thermald / AMD EPP)
#   3. Detect NVIDIA hybrid GPUs, RTD3 battery power state, and Wi-Fi quirks
#   4. Write /var/lib/qynvix/hardware-profile.json for QYNVIX Welcome & QA
# ==============================================================================
set -euo pipefail

STATE_DIR="/var/lib/qynvix"
REPORT_FILE="${STATE_DIR}/hardware-profile.json"
LOG_TAG="qynvix-hw-detect"

mkdir -p "${STATE_DIR}"

log() {
  logger -t "${LOG_TAG}" -- "$1"
  echo "[${LOG_TAG}] $1"
}

log "Starting QYNVIX hardware & driver auto-detection..."

# 1. CPU Vendor & Power/Thermal Optimization
CPU_VENDOR="$(awk -F: '/vendor_id/ {gsub(/^[ \t]+/, "", $2); print $2; exit}' /proc/cpuinfo || echo unknown)"
if [ "${CPU_VENDOR}" = "GenuineIntel" ]; then
  log "Intel CPU detected — ensuring thermald active thermal management is running."
  systemctl start thermald.service 2>/dev/null || true
elif [ "${CPU_VENDOR}" = "AuthenticAMD" ]; then
  log "AMD CPU detected — using amd-pstate-epp & tuned-ppd power profile control."
  systemctl stop thermald.service 2>/dev/null || true
fi

# 2. GPU & Hardware Video Acceleration Detection
PCI_VGA="$(lspci -nn 2>/dev/null | grep -iE 'VGA|3D|Display' || true)"
GPU_HAS_INTEL="false"
GPU_HAS_AMD="false"
GPU_HAS_NVIDIA="false"
NVIDIA_DRIVER_ACTIVE="false"
NVIDIA_RTD3_ACTIVE="false"
VAAPI_READY="false"

echo "${PCI_VGA}" | grep -qi 'Intel' && GPU_HAS_INTEL="true"
echo "${PCI_VGA}" | grep -qiE 'AMD|ATI' && GPU_HAS_AMD="true"
echo "${PCI_VGA}" | grep -qi 'NVIDIA' && GPU_HAS_NVIDIA="true"
lsmod | grep -q '^nvidia ' && NVIDIA_DRIVER_ACTIVE="true"

if [ "${NVIDIA_DRIVER_ACTIVE}" = "true" ] && [ -r /proc/driver/nvidia/gpus ]; then
  if grep -rqi "Dynamic Power Management" /proc/driver/nvidia/gpus/*/power 2>/dev/null; then
    NVIDIA_RTD3_ACTIVE="true"
  fi
fi

if [ -e /dev/dri/renderD128 ]; then
  if command -v vainfo >/dev/null 2>&1 && vainfo --display drm --device /dev/dri/renderD128 >/dev/null 2>&1; then
    VAAPI_READY="true"
  elif [ "${GPU_HAS_INTEL}" = "true" ] || [ "${GPU_HAS_AMD}" = "true" ] || [ "${NVIDIA_DRIVER_ACTIVE}" = "true" ]; then
    VAAPI_READY="true"
  fi
fi

if [ "${GPU_HAS_NVIDIA}" = "true" ] && [ "${NVIDIA_DRIVER_ACTIVE}" = "false" ]; then
  log "NVIDIA GPU detected on safe open fallback — QYNVIX NVIDIA Edition recommended for full acceleration & RTD3 battery savings."
fi

# 3. Wireless & Bluetooth Detection
PCI_NET="$(lspci -nn 2>/dev/null | grep -iE 'Network|Wireless|Wi-Fi' || true)"
WIFI_VENDOR="none_or_usb"
if echo "${PCI_NET}" | grep -qi 'Intel'; then
  WIFI_VENDOR="intel"
elif echo "${PCI_NET}" | grep -qi 'Realtek'; then
  WIFI_VENDOR="realtek"
elif echo "${PCI_NET}" | grep -qi 'MediaTek'; then
  WIFI_VENDOR="mediatek"
elif echo "${PCI_NET}" | grep -qi 'Qualcomm\|Atheros'; then
  WIFI_VENDOR="qualcomm"
elif echo "${PCI_NET}" | grep -qi 'Broadcom'; then
  WIFI_VENDOR="broadcom"
  log "Broadcom Wi-Fi detected — standard open driver active where supported; USB Ethernet/tethering available as recovery fallback."
fi

BT_PRESENT="false"
if [ -d /sys/class/bluetooth ] && [ -n "$(ls -A /sys/class/bluetooth 2>/dev/null || true)" ]; then
  BT_PRESENT="true"
fi

# 4. Audio DSP / SOF Detection
AUDIO_STACK="standard"
if [ -r /proc/asound/cards ]; then
  if grep -qi 'sof' /proc/asound/cards; then
    AUDIO_STACK="sof-dsp"
  elif grep -qi 'HDA' /proc/asound/cards; then
    AUDIO_STACK="hda-audio"
  fi
fi

# 5. OEM Laptop Platform Detection (Battery health & ACPI platform profiles)
SYS_VENDOR="$(cat /sys/class/dmi/id/sys_vendor 2>/dev/null || echo unknown)"
PRODUCT_NAME="$(cat /sys/class/dmi/id/product_name 2>/dev/null || echo unknown)"
PLATFORM_PROFILES="$(cat /sys/firmware/acpi/platform_profile_choices 2>/dev/null || echo unsupported)"

# 6. Write machine-readable hardware profile
cat > "${REPORT_FILE}" <<EOF
{
  "timestamp_utc": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "kernel": "$(uname -r)",
  "cpu_vendor": "${CPU_VENDOR}",
  "sys_vendor": "${SYS_VENDOR//\"/}",
  "product_name": "${PRODUCT_NAME//\"/}",
  "acpi_platform_profiles": "${PLATFORM_PROFILES}",
  "gpu": {
    "intel": ${GPU_HAS_INTEL},
    "amd": ${GPU_HAS_AMD},
    "nvidia": ${GPU_HAS_NVIDIA},
    "nvidia_module_active": ${NVIDIA_DRIVER_ACTIVE},
    "nvidia_rtd3_active": ${NVIDIA_RTD3_ACTIVE},
    "vaapi_hw_decode": ${VAAPI_READY}
  },
  "wifi_vendor": "${WIFI_VENDOR}",
  "bluetooth_present": ${BT_PRESENT},
  "audio_stack": "${AUDIO_STACK}"
}
EOF

log "Hardware profile written to ${REPORT_FILE} (Vendor: ${SYS_VENDOR}, Wi-Fi: ${WIFI_VENDOR}, Audio: ${AUDIO_STACK}, VA-API: ${VAAPI_READY})."
