# QYNVIX OS — Real-Laptop Hardware Certification Matrix

Use this matrix together with `sudo qynvix-doctor --export` to certify real laptops before promoting a QYNVIX release image.

## Hardware Test Matrix

| Tier | Laptop Profile | Target ISO | Boot Mode | GPU / VA-API | Wi-Fi / BT | Audio / SOF | Suspend / Resume | Battery / Thermal | Result |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| **T1** | Modern Intel Core / Core Ultra (NVMe + VMD) | `QYNVIX-x86_64.iso` | UEFI + Secure Boot | Intel `i915`/`xe` + QuickSync | Intel AX201/AX211/BE200 | SOF DSP + DMIC | `s2idle` + lid wake | `intel_pstate` + `thermald` | Pending |
| **T1** | Modern AMD Ryzen 6000/7000/8000/AI | `QYNVIX-x86_64.iso` | UEFI + Secure Boot | `amdgpu` + VA-API | MediaTek / Realtek / Qualcomm | HDA / SOF | `s2idle` (`S0ix`) | `amd-pstate-epp` + `tuned` | Pending |
| **T1** | Hybrid NVIDIA Optimus (RTX 20/30/40/50) | `QYNVIX-NVIDIA-x86_64.iso` | UEFI | `nvidia-open` + PRIME + NVDEC | Intel / Realtek | HDA / SOF | VRAM preserve + resume | RTD3 dGPU ~0W idle | Pending |
| **T2** | Older Laptop (8–12 yrs old, SATA/HDD) | `QYNVIX-x86_64.iso` | Legacy BIOS | Intel / Radeon / `simpledrm` | Intel / Atheros / USB tether | HDA | `deep` (S3) | `tuned` power-saver | Pending |
| **T2** | Ultrabook / 2-in-1 (HiDPI + USB4 Dock) | `QYNVIX-x86_64.iso` | UEFI + TPM2 | Fractional scaling + external 4K | Wi-Fi 6E/7 + BT Audio | PipeWire + AAC/LDAC | Dock hotplug + resume | Charge threshold + ALS | Pending |

## Mandatory Pass Criteria (Zero-Compromise Release Gate)
1. **Clean Boot & Branding:** QYNVIX Plymouth splash renders cleanly; GRUB, GDM login screen, and Settings → About show **100% pure QYNVIX** identity.
2. **Zero Critical Firmware Failures:** `sudo qynvix-doctor` reports **0 FAIL** items and no blocking missing-firmware errors in `dmesg`.
3. **Suspend/Resume Reliability:** `sudo qynvix-doctor --suspend-test` wakes cleanly within 15 seconds with working display, touchpad, audio, and Wi-Fi.
4. **Security Baseline:** SELinux `Enforcing`, `firewalld` active, LUKS2 encryption verified (on encrypted installs), hardened `sysctl`, and Google Safe Browsing policy active.
5. **Rollback Proof:** `sudo bootc status` confirms atomic image tracking and GRUB retains previous known-good deployment.
