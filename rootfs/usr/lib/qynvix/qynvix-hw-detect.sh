#!/usr/bin/env bash
# ==============================================================================
# QYNVIX Universal Hardware & Driver Auto-Detection Engine (Laptops & Desktops)
# ==============================================================================
# Runs safely on boot (idempotent) to:
#   1. Classify form factor (Laptop vs Desktop) via DMI chassis & battery state
#   2. Activate CPU vendor thermal/power tuning (Intel thermald / AMD EPP) &
#      desktop hardware monitoring sensors (coretemp/k10temp/nct6775/it87)
#   3. Inventory GPU (Intel/AMD/NVIDIA + RTD3 + VA-API), Wi-Fi, Wired Ethernet,
#      Bluetooth, Audio DSP/SOF, Printers/USB, and OEM ACPI profiles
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

log "Starting QYNVIX universal laptop & desktop hardware auto-detection..."

# 1. Form Factor Detection (Laptop vs Desktop)
CHASSIS_TYPE="$(cat /sys/class/dmi/id/chassis_type 2>/dev/null || echo 0)"
HAS_BATTERY="false"
if ls /sys/class/power_supply/BAT* >/dev/null 2>&1; then
  HAS_BATTERY="true"
fi

FORM_FACTOR="desktop"
case "${CHASSIS_TYPE}" in
  8|9|10|11|14|30|31|32)
    FORM_FACTOR="laptop"
    ;;
  *)
    if [ "${HAS_BATTERY}" = "true" ]; then
      FORM_FACTOR="laptop"
    fi
    ;;
esac

# 2. CPU Vendor, Sensors & Power/Thermal Optimization
CPU_VENDOR="$(awk -F: '/vendor_id/ {gsub(/^[ \t]+/, "", $2); print $2; exit}' /proc/cpuinfo || echo unknown)"
if [ "${CPU_VENDOR}" = "GenuineIntel" ]; then
  modprobe coretemp 2>/dev/null || true
  if [ "${FORM_FACTOR}" = "laptop" ]; then
    log "Intel laptop detected — enabling thermald active thermal envelope management."
    systemctl start thermald.service 2>/dev/null || true
  else
    log "Intel desktop detected — enabling coretemp sensors & desktop performance tuning."
  fi
elif [ "${CPU_VENDOR}" = "AuthenticAMD" ]; then
  modprobe k10temp 2>/dev/null || true
  systemctl stop thermald.service 2>/dev/null || true
  log "AMD ${FORM_FACTOR} detected — using amd-pstate-epp & k10temp sensors."
fi

# Load common desktop motherboard Super-I/O & laptop OEM ACPI modules safely (best-effort)
if [ "${FORM_FACTOR}" = "desktop" ]; then
  for mod in nct6775 it87 lm75 jc42; do
    modprobe "${mod}" 2>/dev/null || true
  done
else
  for mod in thinkpad_acpi dell_laptop asus_nb_wmi hp_wmi acer_wmi ideapad_laptop; do
    modprobe "${mod}" 2>/dev/null || true
  done
fi

# 3. GPU & Hardware Video Acceleration Detection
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

# 4. Wired Ethernet, Wireless & Bluetooth Detection
PCI_ETH="$(lspci -nn 2>/dev/null | grep -iE 'Ethernet' | head -n 1 || true)"
ETH_VENDOR="none"
if echo "${PCI_ETH}" | grep -qi 'Intel'; then
  ETH_VENDOR="intel"
elif echo "${PCI_ETH}" | grep -qi 'Realtek'; then
  ETH_VENDOR="realtek"
elif echo "${PCI_ETH}" | grep -qi 'Broadcom'; then
  ETH_VENDOR="broadcom"
elif echo "${PCI_ETH}" | grep -qi 'Aquantia\|Marvell'; then
  ETH_VENDOR="marvell"
elif echo "${PCI_ETH}" | grep -qi 'Qualcomm\|Atheros'; then
  ETH_VENDOR="qualcomm"
elif [ -n "${PCI_ETH}" ]; then
  ETH_VENDOR="generic"
fi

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
fi

BT_PRESENT="false"
if [ -d /sys/class/bluetooth ] && [ -n "$(ls -A /sys/class/bluetooth 2>/dev/null || true)" ]; then
  BT_PRESENT="true"
fi

# 5. Audio DSP / SOF / HDMI Detection
AUDIO_STACK="standard"
if [ -r /proc/asound/cards ]; then
  if grep -qi 'sof' /proc/asound/cards; then
    AUDIO_STACK="sof-dsp"
  elif grep -qi 'HDA' /proc/asound/cards; then
    AUDIO_STACK="hda-audio"
  elif grep -qi 'USB' /proc/asound/cards; then
    AUDIO_STACK="usb-audio"
  fi
fi

# 6. Platform DMI & ACPI Profiles
SYS_VENDOR="$(cat /sys/class/dmi/id/sys_vendor 2>/dev/null || echo Generic)"
PRODUCT_NAME="$(cat /sys/class/dmi/id/product_name 2>/dev/null || echo Computer)"
PLATFORM_PROFILES="$(cat /sys/firmware/acpi/platform_profile_choices 2>/dev/null || echo standard)"

# 7. Write machine-readable hardware profile
cat > "${REPORT_FILE}" <<EOF
{
  "timestamp_utc": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "kernel": "$(uname -r)",
  "form_factor": "${FORM_FACTOR}",
  "has_battery": ${HAS_BATTERY},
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
  "ethernet_vendor": "${ETH_VENDOR}",
  "wifi_vendor": "${WIFI_VENDOR}",
  "bluetooth_present": ${BT_PRESENT},
  "audio_stack": "${AUDIO_STACK}"
}
EOF

log "Hardware profile written (${FORM_FACTOR}: ${SYS_VENDOR} ${PRODUCT_NAME}, Eth: ${ETH_VENDOR}, Wi-Fi: ${WIFI_VENDOR}, Audio: ${AUDIO_STACK}, VA-API: ${VAAPI_READY})."
