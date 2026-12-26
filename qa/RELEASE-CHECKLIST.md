# QYNVIX OS — Safe USB Flashing & Release Hardening Checklist

> **WARNING — DESTRUCTIVE DISK OPERATION SAFETY:**
> Writing an ISO image to a USB flash drive **permanently erases all data** on the target drive.
> - NEVER run `dd` or a disk imager without double-checking the exact removable USB device path (`lsblk`).
> - NEVER target `/dev/sda` or `/dev/nvme0n1` (your internal OS drive).
> - Always test the ISO inside our isolated QEMU/KVM lab (`./lab/run-vm-uefi.sh iso`) **before** touching any physical USB drive or real laptop.

---

## Step 1 — Verify ISO Integrity Before Flashing
Verify the SHA-256 checksum matches the build output:
```bash
cd output/bootiso
sha256sum -c QYNVIX-x86_64.iso.sha256
```

## Step 2 — Create a Bootable Test USB Stick Safely
- **Option A (Recommended — Multi-ISO Safe Tool):** Copy `QYNVIX-x86_64.iso` (and `QYNVIX-NVIDIA-x86_64.iso`) directly onto a **Ventoy** USB stick so you can test both editions cleanly without re-formatting.
- **Option B (Linux Direct Write — Double-Check Device First!):**
  ```bash
  # 1. Identify ONLY your removable USB stick (look at SIZE and RM=1):
  lsblk -o NAME,SIZE,RM,MODEL,TRAN

  # 2. Replace /dev/sdX ONLY with your verified removable USB device:
  sudo dd if=output/bootiso/QYNVIX-x86_64.iso of=/dev/sdX bs=4M status=progress oflag=sync
  sync
  ```

## Step 3 — First-Boot Hardware Triage Commands (On Test Laptop)
Run these commands inside QYNVIX after booting or installing on a test laptop:

```bash
# 1. Full QYNVIX Release Audit & Sanitized Report Export
sudo qynvix-doctor --export

# 2. Inspect Kernel Hardware & Driver Errors (if any device misbehaves)
sudo dmesg --level=err,warn | tail -n 50

# 3. Inspect Systemd Boot & Service Failures
systemctl --failed
journalctl -b -p err --no-pager

# 4. Guided 15-Second Suspend/Resume Hardware Test
sudo qynvix-doctor --suspend-test

# 5. Verify Atomic Rollback & Update Status
sudo bootc status
```
