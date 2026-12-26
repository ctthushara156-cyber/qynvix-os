# QYNVIX OS — Flagship Universal Laptop OS

**QYNVIX** is a hardened, atomic, gesture-first laptop Operating System engineered for broad x86_64 hardware compatibility, automatic driver & firmware enablement, and rock-solid automatic security updates.

## Core Architecture
- **Desktop UX:** GNOME on Wayland (tap-to-click, 1:1 touchpad gestures, fractional HiDPI scaling, VRR, dark mode).
- **Atomic OS & Auto-Updates:** `bootc` / OSTree immutable rootfs built from `Containerfile`, with background automatic updates (`bootc-fetch-apply-updates.timer`) and instant rollback on boot failure.
- **High Security (Verified Immutable Architecture):**
  - Immutable OS image + **Sigstore/Cosign** cryptographic signing in CI/CD
  - **SELinux Enforcing**, **firewalld** default-deny, hardened kernel `sysctl` defaults
  - **LUKS2 + TPM2** full-disk encryption at install time
  - **Google Safe Browsing Enhanced Protection** + HTTPS-Only enforced via Chromium managed policy
- **Auto Hardware & Driver Enablement:**
  - Full `linux-firmware`, Intel/AMD microcode & Mesa GPUs, Intel SOF + ALSA UCM audio, Thunderbolt/USB4 (`bolt`), `fwupd` (LVFS firmware updates), Intel VMD/NVMe/eMMC initramfs modules.
  - `qynvix-hw-detect.service` automatically profiles CPU/GPU/Wi-Fi/ACPI on boot and activates vendor power/thermal tuning.

## Project Structure
- `Containerfile` — Declarative QYNVIX Universal OS image definition (GNOME Wayland, VA-API codecs, Plymouth theme, initramfs rebuild)
- `Containerfile.nvidia` — QYNVIX NVIDIA Flagship Edition (`nvidia-open`, Optimus RTD3 battery save, NVDEC)
- `config/iso-config.toml` — `bootc-image-builder` bootable ISO configuration
- `build/build-qynvix.sh` — Reproducible local builder (`image`, `iso`, `qcow2`, `iso-nvidia`)
- `build/generate-branding-assets.ps1` — Procedural 4K Dark/Light wallpaper & Plymouth logo generator
- `lab/setup-linux-host.sh` — Safe Linux/WSL2 lab setup (Podman, QEMU/KVM, OVMF, swtpm)
- `lab/setup-windows-wsl.ps1` — Windows host WSL2 setup instructions
- `lab/run-vm-uefi.sh` & `lab/run-vm-bios.sh` — Isolated UEFI+vTPM2 and Legacy BIOS test VMs
- `rootfs/` & `rootfs-nvidia/` — Security policies, GNOME defaults, Plymouth `qynvix` boot splash, 4K wallpapers, `qynvix-welcome` GTK4/Libadwaita app, `qynvix-doctor` QA tool, dracut config, and `qynvix-hw-detect`
- `qa/` — Real-laptop hardware certification matrix & safe USB flashing / triage checklist
- `.github/workflows/build-qynvix-iso.yml` — Automated cloud ISO build & Sigstore signing

## Quick Start (Safe Build & VM Test)
> **Safety Note:** All build and VM test commands run inside containers or isolated `.qcow2` virtual disks and never touch your physical drives.

1. **On Linux / WSL2:**
   ```bash
   chmod +x lab/*.sh build/*.sh
   ./lab/setup-linux-host.sh
   ./build/build-qynvix.sh iso
   ```
2. **Test the Bootable ISO in an Isolated UEFI + vTPM2 VM:**
   ```bash
   ./lab/run-vm-uefi.sh iso
   ```
3. **Test Legacy BIOS Fallback:**
   ```bash
   ./lab/run-vm-bios.sh
   ```
