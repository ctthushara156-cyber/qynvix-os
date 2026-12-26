#!/usr/bin/env bash
# ==============================================================================
# QYNVIX OS — Reproducible Container & Bootable ISO Builder
# ==============================================================================
# Runs inside a Linux host or WSL2 using Podman + bootc-image-builder.
# SAFE: Only writes inside ./output/ and Podman container storage.
#
# Usage:
#   ./build/build-qynvix.sh image          # Build Universal QYNVIX OCI image
#   ./build/build-qynvix.sh iso            # Build Universal QYNVIX-x86_64.iso
#   ./build/build-qynvix.sh qcow2          # Build Universal QEMU qcow2 disk
#   ./build/build-qynvix.sh image-nvidia   # Build QYNVIX NVIDIA OCI image
#   ./build/build-qynvix.sh iso-nvidia     # Build QYNVIX-NVIDIA-x86_64.iso
#   ./build/build-qynvix.sh qcow2-nvidia   # Build QYNVIX NVIDIA QEMU qcow2 disk
# ==============================================================================
set -euo pipefail

TARGET="${1:-iso}"
BASE_IMAGE="${IMAGE_NAME:-localhost/qynvix}:${IMAGE_TAG:-latest}"
NVIDIA_IMAGE="${IMAGE_NAME:-localhost/qynvix}-nvidia:${IMAGE_TAG:-latest}"
BUILDER_IMAGE="quay.io/centos-bootc/bootc-image-builder:latest"

if ! command -v podman >/dev/null 2>&1; then
  echo "ERROR: 'podman' is required. Run ./lab/setup-linux-host.sh first."
  exit 1
fi

mkdir -p output

IS_NVIDIA="false"
case "${TARGET}" in
  *-nvidia) IS_NVIDIA="true" ;;
esac

echo "=== [1/3] Building QYNVIX Universal Atomic OS OCI Image (${BASE_IMAGE}) ==="
sudo podman build \
  --pull=newer \
  -t "${BASE_IMAGE}" \
  -f Containerfile \
  .

TARGET_IMAGE="${BASE_IMAGE}"
ISO_FILENAME="QYNVIX-x86_64.iso"

if [ "${IS_NVIDIA}" = "true" ]; then
  echo ""
  echo "=== [1b/3] Layering QYNVIX NVIDIA Flagship Edition (${NVIDIA_IMAGE}) ==="
  sudo podman build \
    --build-arg "BASE_IMAGE=${BASE_IMAGE}" \
    -t "${NVIDIA_IMAGE}" \
    -f Containerfile.nvidia \
    .
  TARGET_IMAGE="${NVIDIA_IMAGE}"
  ISO_FILENAME="QYNVIX-NVIDIA-x86_64.iso"
fi

if [ "${TARGET}" = "image" ] || [ "${TARGET}" = "image-nvidia" ]; then
  echo "DONE: Built ${TARGET_IMAGE} in root container storage."
  exit 0
fi

case "${TARGET}" in
  iso|iso-nvidia)
    BIB_TYPE="anaconda-iso"
    ;;
  qcow2|qcow2-nvidia)
    BIB_TYPE="qcow2"
    ;;
  *)
    echo "Usage: $0 [image|iso|qcow2|image-nvidia|iso-nvidia|qcow2-nvidia]"
    exit 1
    ;;
esac

echo ""
echo "=== [2/3] Generating Bootable Artifact (type: ${BIB_TYPE}, image: ${TARGET_IMAGE}) ==="
SELINUX_OPT=()
if command -v getenforce >/dev/null 2>&1 && [ "$(getenforce 2>/dev/null || true)" != "Disabled" ]; then
  SELINUX_OPT=(--security-opt label=type:unconfined_t)
fi

if [ "${BIB_TYPE}" = "anaconda-iso" ]; then
  echo "Building QYNVIX self-contained installer runtime container..."
  sudo podman build \
    --build-arg "BASE_IMAGE=${TARGET_IMAGE}" \
    -t localhost/qynvix-installer:latest \
    -f Containerfile.installer \
    .

  sudo podman run \
    --rm \
    -it \
    --privileged \
    --security-opt label=disable \
    --security-opt apparmor=unconfined \
    --security-opt seccomp=unconfined \
    -v "$(pwd)/config/iso-config.toml:/config.toml:ro" \
    -v "$(pwd)/output:/output" \
    -v /var/lib/containers/storage:/var/lib/containers/storage \
    --entrypoint /usr/bin/image-builder \
    "${BUILDER_IMAGE}" \
    build bootc-installer \
    --blueprint /config.toml \
    --bootc-ref localhost/qynvix-installer:latest \
    --bootc-installer-payload-ref "${TARGET_IMAGE}" \
    --bootc-default-fs btrfs \
    --output-dir /output
else
  sudo podman run \
    --rm \
    -it \
    --privileged \
    "${SELINUX_OPT[@]}" \
    -v "$(pwd)/config/iso-config.toml:/config.toml:ro" \
    -v "$(pwd)/output:/output" \
    -v /var/lib/containers/storage:/var/lib/containers/storage \
    "${BUILDER_IMAGE}" \
    --type "${BIB_TYPE}" \
    --rootfs btrfs \
    "${TARGET_IMAGE}"
fi

echo ""
echo "=== [3/3] Finalizing & Checksumming Output ==="
if [ "${BIB_TYPE}" = "anaconda-iso" ]; then
  sudo mkdir -p output/bootiso
  ISO_FOUND="$(sudo find output -maxdepth 4 -name '*.iso' -type f | head -n 1)"
  if [ -n "${ISO_FOUND}" ]; then
    sudo mv -f "${ISO_FOUND}" "output/bootiso/${ISO_FILENAME}"
    sudo chown -R "$(id -u):$(id -g)" output/
    (cd output/bootiso && sha256sum "${ISO_FILENAME}" > "${ISO_FILENAME}.sha256")
    echo "SUCCESS: Bootable ISO ready at: output/bootiso/${ISO_FILENAME}"
    echo "SHA256 : $(cat "output/bootiso/${ISO_FILENAME}.sha256")"
    echo "Test safely in VM: ISO_PATH=output/bootiso/${ISO_FILENAME} ./lab/run-vm-uefi.sh iso"
  else
    echo "ERROR: No .iso file found under ./output/"
    exit 1
  fi
elif [ "${BIB_TYPE}" = "qcow2" ] && [ -f "output/qcow2/disk.qcow2" ]; then
  sudo chown -R "$(id -u):$(id -g)" output/
  echo "SUCCESS: Bootable QCOW2 ready at: output/qcow2/disk.qcow2"
  echo "Test safely in VM: ./lab/run-vm-uefi.sh qcow2"
else
  echo "Build finished. Check ./output/ for generated artifacts."
fi
