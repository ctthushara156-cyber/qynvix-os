#!/usr/bin/env bash
# ==============================================================================
# QYNVIX OS — 1278-Day Trial Lifecycle Guard
# ==============================================================================
# Initializes the 1278-day QYNVIX Trial period on first boot after installation
# and tracks elapsed/remaining days safely without ever harming user data.
#
# Activation Hook: Place a valid signed license file at /etc/qynvix/license.key
# (containing "QYNVIX-ACTIVATED") to convert from Trial to Activated edition.
# ==============================================================================
set -euo pipefail

TRIAL_DAYS=1278
STATE_DIR="/var/lib/qynvix"
TRIAL_FILE="${STATE_DIR}/trial.json"
LICENSE_FILE="/etc/qynvix/license.key"
LOG_TAG="qynvix-trial"

mkdir -p "${STATE_DIR}"

NOW_EPOCH="$(date -u +%s)"
# Guard against uninitialized 1970 CMOS clock (wait until clock >= 2026-01-01 = 1767225600)
MIN_VALID_EPOCH=1767225600
if [ "${NOW_EPOCH}" -lt "${MIN_VALID_EPOCH}" ]; then
  NOW_EPOCH="${MIN_VALID_EPOCH}"
fi

# Check optional activation key
ACTIVATED="false"
if [ -r "${LICENSE_FILE}" ] && grep -q '^QYNVIX-ACTIVATED' "${LICENSE_FILE}" 2>/dev/null; then
  ACTIVATED="true"
fi

if [ ! -f "${TRIAL_FILE}" ]; then
  INSTALL_EPOCH="${NOW_EPOCH}"
  EXPIRY_EPOCH=$((INSTALL_EPOCH + TRIAL_DAYS * 86400))
  HIGH_WATER_EPOCH="${NOW_EPOCH}"
  logger -t "${LOG_TAG}" -- "Initialized QYNVIX ${TRIAL_DAYS}-day Trial Edition (expires $(date -u -d "@${EXPIRY_EPOCH}" +%Y-%m-%d))."
else
  INSTALL_EPOCH="$(awk -F: '/"install_epoch"/{gsub(/[^0-9]/,"",$2); print $2; exit}' "${TRIAL_FILE}" || echo "${NOW_EPOCH}")"
  EXPIRY_EPOCH="$(awk -F: '/"expiry_epoch"/{gsub(/[^0-9]/,"",$2); print $2; exit}' "${TRIAL_FILE}" || echo $((NOW_EPOCH + TRIAL_DAYS * 86400)))"
  HIGH_WATER_EPOCH="$(awk -F: '/"last_seen_epoch"/{gsub(/[^0-9]/,"",$2); print $2; exit}' "${TRIAL_FILE}" || echo "${NOW_EPOCH}")"
  [ -n "${INSTALL_EPOCH}" ] || INSTALL_EPOCH="${NOW_EPOCH}"
  [ -n "${EXPIRY_EPOCH}" ] || EXPIRY_EPOCH=$((INSTALL_EPOCH + TRIAL_DAYS * 86400))
  [ -n "${HIGH_WATER_EPOCH}" ] || HIGH_WATER_EPOCH="${NOW_EPOCH}"
fi

# Anti-clock-rollback high-water mark (never lets clock rollback extend trial)
EFFECTIVE_EPOCH="${NOW_EPOCH}"
if [ "${HIGH_WATER_EPOCH}" -gt "${EFFECTIVE_EPOCH}" ]; then
  EFFECTIVE_EPOCH="${HIGH_WATER_EPOCH}"
fi

REMAINING_SECS=$((EXPIRY_EPOCH - EFFECTIVE_EPOCH))
if [ "${REMAINING_SECS}" -lt 0 ]; then
  REMAINING_SECS=0
fi
DAYS_REMAINING=$(((REMAINING_SECS + 86399) / 86400))
DAYS_ELAPSED=$((TRIAL_DAYS - DAYS_REMAINING))
if [ "${DAYS_ELAPSED}" -lt 0 ]; then
  DAYS_ELAPSED=0
fi

STATUS="active"
if [ "${ACTIVATED}" = "true" ]; then
  STATUS="activated"
elif [ "${REMAINING_SECS}" -le 0 ]; then
  STATUS="expired"
elif [ "${DAYS_REMAINING}" -le 30 ]; then
  STATUS="expiring_soon"
fi

INSTALL_DATE="$(date -u -d "@${INSTALL_EPOCH}" +%Y-%m-%d)"
EXPIRY_DATE="$(date -u -d "@${EXPIRY_EPOCH}" +%Y-%m-%d)"

TMP_FILE="${TRIAL_FILE}.tmp"
cat > "${TMP_FILE}" <<EOF
{
  "edition": "QYNVIX Trial",
  "status": "${STATUS}",
  "activated": ${ACTIVATED},
  "trial_days_total": ${TRIAL_DAYS},
  "days_elapsed": ${DAYS_ELAPSED},
  "days_remaining": ${DAYS_REMAINING},
  "install_epoch": ${INSTALL_EPOCH},
  "expiry_epoch": ${EXPIRY_EPOCH},
  "last_seen_epoch": ${EFFECTIVE_EPOCH},
  "install_date_utc": "${INSTALL_DATE}",
  "expiry_date_utc": "${EXPIRY_DATE}"
}
EOF
chmod 0644 "${TMP_FILE}"
mv -f "${TMP_FILE}" "${TRIAL_FILE}"
