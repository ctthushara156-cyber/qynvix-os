#!/usr/bin/env bash
# ==============================================================================
# QYNVIX OS — Safe QEMU/KVM Test VM (UEFI + vTPM 2.0)
# ==============================================================================
# Boots either the QYNVIX Installer ISO or a test QCOW2 virtual disk in a
# 100% isolated virtual machine. NEVER touches physical host drives.
#
# Usage:
#   ./lab/run-vm-uefi.sh iso      # Boot installer ISO onto a fresh virtual disk
#   ./lab/run-vm-uefi.sh installed # Boot previously installed virtual disk
#   ./lab/run-vm-uefi.sh qcow2    # Boot direct bootc qcow2 image
# ==============================================================================
set -euo pipefail

MODE="${1:-iso}"
ISO_PATH="${ISO_PATH:-output/bootiso/QYNVIX-x86_64.iso}"
DIRECT_QCOW2="${DIRECT_QCOW2:-output/qcow2/disk.qcow2}"
VM_DISK="vm-disks/qynvix-uefi-test.qcow2"
TPM_DIR=".cache/tpm/uefi-vm"
RAM_MB="${RAM_MB:-4096}"
CPUS="${CPUS:-4}"

mkdir -p vm-disks "${TPM_DIR}"

# Locate OVMF UEFI firmware across common Linux distros
OVMF_CODE=""
OVMF_VARS_SRC=""
for pair in \
  "/usr/share/edk2/ovmf/OVMF_CODE.fd:/usr/share/edk2/ovmf/OVMF_VARS.fd" \
  "/usr/share/OVMF/OVMF_CODE_4M.fd:/usr/share/OVMF/OVMF_VARS_4M.fd" \
  "/usr/share/OVMF/OVMF_CODE.fd:/usr/share/OVMF/OVMF_VARS.fd" \
  "/usr/share/edk2-ovmf/x64/OVMF_CODE.fd:/usr/share/edk2-ovmf/x64/OVMF_VARS.fd"
do
  code="${pair%%:*}"
  vars="${pair##*:}"
  if [ -f "${code}" ] && [ -f "${vars}" ]; then
    OVMF_CODE="${code}"
    OVMF_VARS_SRC="${vars}"
    break
  fi
done

if [ -z "${OVMF_CODE}" ]; then
  echo "ERROR: OVMF UEFI firmware not found. Run ./lab/setup-linux-host.sh first."
  exit 1
fi

OVMF_VARS="vm-disks/OVMF_VARS-qynvix.fd"
if [ ! -f "${OVMF_VARS}" ]; then
  cp "${OVMF_VARS_SRC}" "${OVMF_VARS}"
fi

# Hardware acceleration if /dev/kvm is available
ACCEL_ARGS=(-accel tcg -cpu qemu64)
if [ -r /dev/kvm ] && [ -w /dev/kvm ]; then
  ACCEL_ARGS=(-enable-kvm -cpu host)
fi

# Start virtual TPM 2.0 (tests LUKS2 + TPM2 security flows safely)
TPM_ARGS=()
SWTPM_PID=""
if command -v swtpm >/dev/null 2>&1; then
  swtpm socket \
    --tpmstate dir="${TPM_DIR}" \
    --ctrl type=unixio,path="${TPM_DIR}/swtpm-sock" \
    --tpm2 \
    --log level=0 &
  SWTPM_PID=$!
  trap 'if [ -n "${SWTPM_PID}" ]; then kill "${SWTPM_PID}" 2>/dev/null || true; fi' EXIT
  sleep 0.5
  TPM_ARGS=(
    -chardev "socket,id=chrtpm,path=${TPM_DIR}/swtpm-sock"
    -tpmdev "emulator,id=tpm0,chardev=chrtpm"
    -device "tpm-tis,tpmdev=tpm0"
  )
fi

EXTRA_DRIVES=()
case "${MODE}" in
  iso)
    if [ ! -f "${ISO_PATH}" ]; then
      echo "ERROR: ISO not found at ${ISO_PATH}. Build it first with: ./build/build-qynvix.sh iso"
      exit 1
    fi
    if [ ! -f "${VM_DISK}" ]; then
      echo "Creating isolated 30G virtual disk: ${VM_DISK}"
      qemu-img create -f qcow2 "${VM_DISK}" 30G
    fi
    EXTRA_DRIVES=(
      -drive "file=${VM_DISK},format=qcow2,if=virtio"
      -cdrom "${ISO_PATH}"
      -boot d
    )
    ;;
  installed)
    if [ ! -f "${VM_DISK}" ]; then
      echo "ERROR: Virtual disk ${VM_DISK} does not exist yet. Run './lab/run-vm-uefi.sh iso' first."
      exit 1
    fi
    EXTRA_DRIVES=(-drive "file=${VM_DISK},format=qcow2,if=virtio")
    ;;
  qcow2)
    if [ ! -f "${DIRECT_QCOW2}" ]; then
      echo "ERROR: QCOW2 image not found at ${DIRECT_QCOW2}. Run './build/build-qynvix.sh qcow2' first."
      exit 1
    fi
    EXTRA_DRIVES=(-drive "file=${DIRECT_QCOW2},format=qcow2,if=virtio")
    ;;
  *)
    echo "Usage: $0 [iso|installed|qcow2]"
    exit 1
    ;;
esac

echo "=== Launching QYNVIX UEFI + vTPM2 Test VM (Mode: ${MODE}) ==="
qemu-system-x86_64 \
  -name "QYNVIX-UEFI-Test" \
  -machine q35 \
  "${ACCEL_ARGS[@]}" \
  -smp "${CPUS}" \
  -m "${RAM_MB}" \
  -drive "if=pflash,format=raw,readonly=on,file=${OVMF_CODE}" \
  -drive "if=pflash,format=raw,file=${OVMF_VARS}" \
  -device virtio-vga-gl \
  -display gtk,gl=on \
  -device intel-hda -device hda-duplex \
  -device usb-ehci -device usb-tablet \
  -netdev user,id=net0,hostfwd=tcp::2222-:22 \
  -device virtio-net-pci,netdev=net0 \
  "${TPM_ARGS[@]}" \
  "${EXTRA_DRIVES[@]}"
