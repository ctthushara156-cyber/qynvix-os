#!/usr/bin/env bash
# ==============================================================================
# QYNVIX OS — Step 2: Safe Linux Build & QEMU/KVM Emulation Lab Setup
# ==============================================================================
# SAFE TO RUN ON: Dedicated Linux build host OR WSL2 (Ubuntu/Debian/Fedora).
# DOES NOT touch physical disks, partitions, or host bootloaders.
# ==============================================================================
set -euo pipefail

echo "=== [QYNVIX Lab] Detecting Linux distribution ==="
if [ -r /etc/os-release ]; then
  # shellcheck disable=SC1091
  . /etc/os-release
  DISTRO="${ID:-unknown}"
else
  echo "ERROR: Cannot detect Linux distribution (/etc/os-release missing)."
  exit 1
fi

echo "Detected distro: ${DISTRO}"

case "${DISTRO}" in
  fedora)
    sudo dnf install -y \
      podman \
      qemu-kvm \
      qemu-img \
      edk2-ovmf \
      swtpm \
      swtpm-tools \
      git \
      curl \
      xorriso \
      jq
    ;;
  ubuntu|debian|pop|linuxmint)
    sudo apt-get update
    sudo apt-get install -y \
      podman \
      qemu-system-x86 \
      qemu-utils \
      ovmf \
      swtpm \
      swtpm-tools \
      git \
      curl \
      xorriso \
      jq \
      uidmap
    ;;
  arch|endeavouros|manjaro)
    sudo pacman -Syu --noconfirm \
      podman \
      qemu-full \
      edk2-ovmf \
      swtpm \
      git \
      curl \
      xorriso \
      jq
    ;;
  *)
    echo "Unsupported distro '${DISTRO}'. Please install manually:"
    echo "  podman, qemu-system-x86_64, qemu-img, OVMF/edk2-ovmf, swtpm, git, curl, xorriso, jq"
    exit 1
    ;;
esac

echo ""
echo "=== [QYNVIX Lab] Checking hardware virtualization (KVM) ==="
if [ -e /dev/kvm ]; then
  echo "OK: /dev/kvm is present (hardware-accelerated VM testing enabled)."
  if ! groups "$USER" | grep -q '\bkvm\b'; then
    echo "Adding $USER to 'kvm' group (log out and back in for group change to take effect)..."
    sudo usermod -aG kvm "$USER" || true
  fi
else
  echo "WARNING: /dev/kvm not found. QEMU will fall back to TCG software emulation (slower, still safe)."
  echo "         Enable Intel VT-x / AMD-V in BIOS/UEFI or nestedVirtualization=true in .wslconfig."
fi

echo ""
echo "=== [QYNVIX Lab] Creating isolated build & VM workspace directories ==="
mkdir -p output vm-disks .cache/tpm

echo ""
echo "=== [QYNVIX Lab] Verifying installed tool versions ==="
podman --version
qemu-system-x86_64 --version | head -n 1
swtpm --version | head -n 1 || true

echo ""
echo "SUCCESS: QYNVIX Safe Build & Emulation Lab is ready!"
echo "Next step: Run './build/build-qynvix.sh iso' to build the bootable QYNVIX ISO."
