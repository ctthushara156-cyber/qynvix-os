#!/usr/bin/env bash
# ==============================================================================
# QYNVIX OS — Safe Atomic Switch to QYNVIX NVIDIA Edition
# ==============================================================================
# Performs a rollback-safe atomic image switch via bootc.
# Your existing QYNVIX deployment remains untouched in GRUB for instant rollback.
# ==============================================================================
set -euo pipefail

CONF="/etc/qynvix/update-channel.conf"
if [ -r "${CONF}" ]; then
  # shellcheck disable=SC1090
  . "${CONF}"
fi

REGISTRY="${QYNVIX_REGISTRY:-}"
IMAGE_TAG="${QYNVIX_NVIDIA_IMAGE:-qynvix-nvidia:latest}"

if [ -z "${REGISTRY}" ]; then
  echo "QYNVIX OTA registry is not configured yet in ${CONF}." >&2
  echo "Either set QYNVIX_REGISTRY in ${CONF} or boot the QYNVIX-NVIDIA-x86_64.iso installer directly." >&2
  exit 2
fi

TARGET_REF="${REGISTRY%/}/${IMAGE_TAG}"
logger -t qynvix-driver-switch -- "Initiating atomic switch to ${TARGET_REF}"
exec bootc switch "${TARGET_REF}"
