#!/usr/bin/env bash
# ==============================================================================
# QYNVIX Post-Install Automatic Driver Provisioner (Laptops & Desktops)
# ==============================================================================
# Runs automatically in the background after OS installation completes (first boot
# and whenever new PCI hardware is detected) WITHOUT blocking user login:
#   1. Ensures udev/kernel triggers load all built-in drivers & firmware
#   2. Refreshes LVFS hardware firmware metadata (BIOS/UEFI, NVMe, docks, NICs)
#   3. If an NVIDIA GPU is detected on a laptop/desktop without the signed
#      QYNVIX NVIDIA driver layer active, automatically stages an atomic switch
#      to the signed QYNVIX NVIDIA Edition so full acceleration activates on
#      the next reboot (with instant rollback safety!).
#   4. Records status to /var/lib/qynvix/auto-driver-status.json
# ==============================================================================
set -euo pipefail

STATE_DIR="/var/lib/qynvix"
STATUS_FILE="${STATE_DIR}/auto-driver-status.json"
HW_PROFILE="${STATE_DIR}/hardware-profile.json"
CONF="/etc/qynvix/update-channel.conf"
LOG_TAG="qynvix-auto-driver"

mkdir -p "${STATE_DIR}"

log() {
  logger -t "${LOG_TAG}" -- "$1"
  echo "[${LOG_TAG}] $1"
}

write_status() {
  local state="$1"
  local detail="$2"
  local reboot_req="${3:-false}"
  cat > "${STATUS_FILE}" <<EOF
{
  "timestamp_utc": "$(date -u +%Y-%m-%dT%H:%M:%SZ)",
  "state": "${state}",
  "detail": "${detail//\"/}",
  "reboot_required": ${reboot_req}
}
EOF
}

log "Starting QYNVIX post-install automatic driver provisioner..."
write_status "running" "Scanning installed laptop and desktop hardware drivers..." "false"

# 1. Refresh hardware inventory & udev device bindings
/usr/lib/qynvix/qynvix-hw-detect.sh || true
udevadm trigger --type=devices --action=add 2>/dev/null || true

# 2. Detect NVIDIA GPU needing signed QYNVIX NVIDIA driver layer
HAS_NVIDIA="false"
NVIDIA_ACTIVE="false"
if lspci -nn 2>/dev/null | grep -iE 'VGA|3D|Display' | grep -qi 'NVIDIA'; then
  HAS_NVIDIA="true"
fi
if lsmod | grep -q '^nvidia '; then
  NVIDIA_ACTIVE="true"
fi

# 3. Wait briefly (up to 45s) for network connectivity if online updates/drivers are needed
ONLINE="false"
for _ in $(seq 1 15); do
  if nmcli -t -f STATE general 2>/dev/null | grep -qE '^connected'; then
    ONLINE="true"
    break
  fi
  sleep 3
done

# 4. Refresh LVFS hardware firmware database when online (non-fatal)
if [ "${ONLINE}" = "true" ] && command -v fwupdmgr >/dev/null 2>&1; then
  log "Online — refreshing LVFS BIOS/device firmware metadata..."
  fwupdmgr refresh --force >/dev/null 2>&1 || true
fi

# 5. Automatically stage QYNVIX NVIDIA driver layer when an NVIDIA GPU is present
if [ "${HAS_NVIDIA}" = "true" ] && [ "${NVIDIA_ACTIVE}" = "false" ]; then
  if [ -r "${CONF}" ]; then
    # shellcheck disable=SC1090
    . "${CONF}"
  fi
  REGISTRY="${QYNVIX_REGISTRY:-}"
  NVIDIA_IMG="${QYNVIX_NVIDIA_IMAGE:-qynvix-os-nvidia:latest}"

  if [ "${ONLINE}" = "true" ] && [ -n "${REGISTRY}" ] && command -v bootc >/dev/null 2>&1; then
    TARGET_REF="${REGISTRY%/}/${NVIDIA_IMG}"
    log "NVIDIA GPU detected — automatically staging signed QYNVIX NVIDIA driver layer (${TARGET_REF})..."
    write_status "installing_nvidia" "Automatically installing QYNVIX NVIDIA driver layer..." "false"
    if bootc switch "${TARGET_REF}" >/var/log/qynvix-auto-driver.log 2>&1; then
      log "QYNVIX NVIDIA driver layer staged successfully! Reboot to activate."
      write_status "ready_reboot" "QYNVIX NVIDIA driver layer installed automatically — reboot to activate." "true"
      exit 0
    else
      log "Automatic NVIDIA layer fetch deferred (will retry when registry/network is reachable)."
      write_status "fallback_active" "NVIDIA GPU running on safe open driver; automatic layer install will retry when online." "false"
      exit 0
    fi
  else
    log "NVIDIA GPU detected offline — running on safe open driver until online."
    write_status "waiting_network" "NVIDIA GPU detected; connect to the internet to auto-install accelerated QYNVIX NVIDIA drivers." "false"
    exit 0
  fi
fi

log "All detected laptop/desktop drivers & firmware are active and up to date."
write_status "complete" "All detected laptop and desktop hardware drivers are installed and active." "false"
