# ==============================================================================
# QYNVIX — Universal Laptop & Desktop OS (Trial Edition — 1278 Days)
# ==============================================================================
# Desktop   : GNOME Wayland (clean, gesture-first UX for laptops & desktops)
# Hardware  : Universal x86_64 Laptop & Desktop Drivers + Post-Install Auto-Driver
#             Engine (Intel/AMD/NVIDIA, VA-API/Vulkan, Ethernet, Wi-Fi, BT,
#             PipeWire + SOF/HDA/USB Audio, Thunderbolt/USB4, Printers/Scanners,
#             Motherboard Sensors, fwupd LVFS)
# Security  : Immutable rootfs, SELinux Enforcing, Firewalld, Kernel Hardening,
#             Google Safe Browsing Enhanced Protection, Signed Atomic OTA Updates
# Trial     : 1278-day non-destructive Trial lifecycle guard
# ==============================================================================

ARG BASE_RELEASE=45
FROM quay.io/fedora-ostree-desktops/silverblue:${BASE_RELEASE}

LABEL containers.bootc=1 \
      ostree.bootable=1 \
      org.opencontainers.image.title="QYNVIX" \
      org.opencontainers.image.description="Universal laptop and desktop OS with automated post-install driver provisioning, hardened atomic security updates, and 1278-day trial edition." \
      org.opencontainers.image.vendor="QYNVIX"

# 1. Enable multimedia hardware-acceleration repos & install universal laptop + desktop drivers,
#    codecs, printers/scanners, sensors, power/thermal, security, Plymouth, and GTK4 Welcome deps
RUN set -eux; \
    REL="$(rpm -E %fedora)"; \
    dnf install -y \
      "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-${REL}.noarch.rpm" \
      "https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-${REL}.noarch.rpm"; \
    dnf install -y --setopt=install_weak_deps=False --skip-unavailable \
      linux-firmware \
      alsa-sof-firmware \
      alsa-firmware \
      alsa-ucm \
      fwupd \
      pciutils \
      usbutils \
      lm_sensors \
      bolt \
      iio-sensor-proxy \
      fprintd \
      pipewire-plugin-libcamera \
      NetworkManager-wifi \
      NetworkManager-bluetooth \
      NetworkManager-wwan \
      NetworkManager-ppp \
      NetworkManager-adsl \
      ModemManager \
      usb_modeswitch \
      bluez \
      bluez-tools \
      iw \
      rfkill \
      ethtool \
      cups \
      cups-filters \
      hplip \
      sane-backends \
      mesa-dri-drivers \
      mesa-vulkan-drivers \
      intel-media-driver \
      libva-intel-driver \
      libva-utils \
      vulkan-tools \
      gstreamer1-vaapi \
      gstreamer1-plugins-good \
      gstreamer1-plugins-bad-free \
      gstreamer1-plugin-libav \
      thermald \
      tuned \
      tuned-ppd \
      firewalld \
      distrobox \
      chromium \
      plymouth \
      plymouth-plugin-two-step \
      plymouth-theme-spinner \
      python3-gobject \
      libadwaita \
      gtk4; \
    dnf swap -y mesa-va-drivers mesa-va-drivers-freeworld || true; \
    dnf swap -y mesa-vdpau-drivers mesa-vdpau-drivers-freeworld || true; \
    dnf swap -y ffmpeg-free ffmpeg --allowerasing || true; \
    dnf clean all; \
    rm -rf /var/cache/dnf/*

# 2. Copy QYNVIX rootfs overlays AFTER package install so QYNVIX identity & configs always take precedence
COPY rootfs/ /

# 3. Set permissions on QYNVIX scripts/apps, configure QYNVIX Firmware namespace, assemble Plymouth & update caches
RUN set -eux; \
    chmod 0755 \
      /usr/lib/qynvix/qynvix-hw-detect.sh \
      /usr/lib/qynvix/qynvix-auto-driver.sh \
      /usr/lib/qynvix/qynvix-switch-nvidia.sh \
      /usr/lib/qynvix/qynvix-trial-guard.sh \
      /usr/lib/qynvix/qynvix-trial-notifier.py \
      /usr/lib/qynvix/qynvix-welcome.py \
      /usr/lib/systemd/system-sleep/qynvix-resume-fix.sh \
      /usr/bin/qynvix-welcome \
      /usr/bin/qynvix-doctor \
      /usr/bin/qynvix-trial-status; \
    chmod 0644 \
      /usr/lib/systemd/system/qynvix-hw-detect.service \
      /usr/lib/systemd/system/qynvix-auto-driver.service \
      /usr/lib/systemd/system/qynvix-trial-guard.service \
      /usr/lib/systemd/system/qynvix-trial-guard.timer; \
    # Expose unified QYNVIX Firmware path (/usr/lib/qynvix/firmware -> /usr/lib/firmware),
    # preserve redistributable hardware vendor licenses, and generate QYNVIX Firmware manifest
    ln -sfn ../firmware /usr/lib/qynvix/firmware; \
    mkdir -p /usr/share/licenses/qynvix-firmware; \
    for lic in /usr/share/licenses/*firmware*; do \
      [ -d "${lic}" ] && cp -an "${lic}/." /usr/share/licenses/qynvix-firmware/ || true; \
    done; \
    FW_COUNT="$(find -L /usr/lib/qynvix/firmware -type f | wc -l)"; \
    printf '{\n  "name": "QYNVIX Firmware",\n  "version": "1.1",\n  "path": "/usr/lib/qynvix/firmware",\n  "blob_count": %s\n}\n' "${FW_COUNT}" > /usr/lib/qynvix/firmware-manifest.json; \
    chmod 0644 /usr/lib/qynvix/firmware-manifest.json; \
    if [ -d /usr/share/plymouth/themes/spinner ]; then \
      cp -an /usr/share/plymouth/themes/spinner/*.png /usr/share/plymouth/themes/qynvix/ || true; \
    fi; \
    plymouth-set-default-theme qynvix; \
    dconf update; \
    gtk-update-icon-cache -f -t /usr/share/icons/hicolor || true

# 4. Rebuild universal (--no-hostonly) initramfs with QYNVIX Plymouth splash + laptop/desktop storage & bus drivers
RUN set -eux; \
    for moddir in /usr/lib/modules/*; do \
      [ -d "${moddir}" ] || continue; \
      kver="$(basename "${moddir}")"; \
      echo "Rebuilding QYNVIX universal initramfs for kernel ${kver}..."; \
      DRACUT_NO_XATTR=1 dracut --no-hostonly --force --add plymouth "${moddir}/initramfs.img" "${kver}"; \
    done

# 5. Enable core security, power, connectivity, printers, firmware, auto-driver, trial, and atomic update services
RUN set -eux; \
    systemctl enable \
      firewalld.service \
      tuned.service \
      bluetooth.service \
      ModemManager.service \
      cups.service \
      fwupd-refresh.timer \
      bootc-fetch-apply-updates.timer \
      qynvix-hw-detect.service \
      qynvix-auto-driver.service \
      qynvix-trial-guard.service \
      qynvix-trial-guard.timer

# 6. Enforce 100% pure QYNVIX Identity (scrub all upstream OS names & logos from runtime)
RUN set -eux; \
    ln -sf ../usr/lib/os-release /etc/os-release; \
    printf 'QYNVIX\n' > /usr/lib/system-release; \
    ln -sf ../usr/lib/system-release /etc/system-release; \
    printf 'cpe:/o:qynvix:qynvix:1.0\n' > /usr/lib/system-release-cpe; \
    ln -sf ../usr/lib/system-release-cpe /etc/system-release-cpe; \
    printf 'QYNVIX (\\l)\n\n' > /usr/lib/issue; \
    cp -f /usr/lib/issue /usr/lib/issue.net; \
    ln -sf ../usr/lib/issue /etc/issue; \
    ln -sf ../usr/lib/issue.net /etc/issue.net; \
    rm -f /etc/fedora-release /usr/lib/fedora-release /etc/redhat-release /usr/lib/redhat-release; \
    if [ -d /usr/share/pixmaps ]; then \
      for f in /usr/share/pixmaps/*logo*.png /usr/share/pixmaps/system-logo*.png; do \
        [ -e "${f}" ] && ln -sf /usr/share/plymouth/themes/qynvix/watermark.png "${f}"; \
      done; \
      for f in /usr/share/pixmaps/*logo*.svg; do \
        [ -e "${f}" ] && ln -sf /usr/share/icons/hicolor/scalable/apps/org.qynvix.Welcome.svg "${f}"; \
      done; \
    fi; \
    dconf update

# 7. Validate bootc container lint rules (if bootc is present)
RUN if command -v bootc >/dev/null 2>&1; then bootc container lint; fi
