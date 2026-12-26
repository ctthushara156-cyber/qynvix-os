#!/usr/bin/env bash
# ==============================================================================
# QYNVIX OS — Safe QEMU/KVM Test VM (Legacy BIOS Compatibility Verification)
# ==============================================================================
# Verifies that QYNVIX boots cleanly on older non-UEFI laptops.
# NEVER touches physical host drives.
# ==============================================================================
set -euo pipefail

ISO_PATH="${ISO_PATH:-output/bootiso/QYNVIX-x86_64.iso}"
VM_DISK="vm-disks/qynvix-bios-test.qcow2"
RAM_MB="${RAM_MB:-4096}"
CPUS="${CPUS:-4}"

mkdir -p vm-disks

if [ ! -f "${ISO_PATH}" ]; then
  echo "ERROR: ISO not found at ${ISO_PATH}. Build it first with: ./build/build-qynvix.sh iso"
  exit 1
fi

if [ ! -f "${VM_DISK}" ]; then
  echo "Creating isolated 30G virtual disk (Legacy BIOS test): ${VM_DISK}"
  qemu-img create -f qcow2 "${VM_DISK}" 30G
fi

ACCEL_ARGS=(-accel tcg -cpu qemu64)
if [ -r /dev/kvm ] && [ -w /dev/kvm ]; then
  ACCEL_ARGS=(-enable-kvm -cpu host)
fi

echo "=== Launching QYNVIX Legacy BIOS Compatibility Test VM ==="
qemu-system-x86_64 \
  -name "QYNVIX-BIOS-Test" \
  -machine pc \
  "${ACCEL_ARGS[@]}" \
  -smp "${CPUS}" \
  -m "${RAM_MB}" \
  -vga virtio \
  -device intel-hda -device hda-duplex \
  -device usb-ehci -device usb-tablet \
  -netdev user,id=net0 \
  -device virtio-net-pci,netdev=net0 \
  -drive "file=${VM_DISK},format=qcow2,if=virtio" \
  -cdrom "${ISO_PATH}" \
  -boot d
