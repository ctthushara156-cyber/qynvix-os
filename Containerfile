# ==============================================================================
# QYNVIX OS — Flagship Universal Laptop OS (Atomic OCI / bootc Image)
# ==============================================================================
# Desktop   : GNOME (Wayland-first, gesture-native laptop UX)
# Security  : Immutable rootfs, SELinux Enforcing, Firewalld, Kernel Hardening,
#             Google Safe Browsing Enhanced Protection, Signed Atomic OTA Updates
# Hardware  : Full linux-firmware, Intel/AMD GPUs + VA-API/Vulkan Hardware Video
#             Decode, SOF Audio, Wi-Fi/BT/WWAN, Thunderbolt/USB4, fwupd LVFS,
#             Automated Hardware & Driver Detection Engine
# ==============================================================================

ARG BASE_RELEASE=43
FROM quay.io/fedora-ostree-desktops/silverblue:${BASE_RELEASE}

LABEL containers.bootc=1 \
      ostree.bootable=1 \
      org.opencontainers.image.title="QYNVIX OS" \
      org.opencontainers.image.description="Flagship universal laptop OS with GNOME Wayland, automated hardware enablement, hardware video codecs, and hardened atomic security updates." \
      org.opencontainers.image.vendor="QYNVIX Project"

# 1. Enable multimedia hardware-acceleration repos & install universal laptop drivers, codecs,
#    power/thermal management, security, Plymouth, and GTK4 Welcome dependencies
RUN set -eux; \
    REL="$(rpm -E %fedora)"; \
    dnf install -y \
      "https://mirrors.rpmfusion.org/free/fedora/rpmfusion-free-release-${REL}.noarch.rpm" \
      "https://mirrors.rpmfusion.org/nonfree/fedora/rpmfusion-nonfree-release-${REL}.noarch.rpm"; \
    dnf install -y --setopt=install_weak_deps=False --skip-unavailable \
      linux-firmware \
      alsa-sof-firmware \
      alsa-ucm \
      fwupd \
      pciutils \
      usbutils \
      bolt \
      iio-sensor-proxy \
      fprintd \
      pipewire-plugin-libcamera \
      NetworkManager-wifi \
      NetworkManager-bluetooth \
      NetworkManager-wwan \
      ModemManager \
      usb_modeswitch \
      bluez \
      bluez-tools \
      iw \
      rfkill \
      ethtool \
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

# 3. Set permissions on QYNVIX scripts/apps, assemble Plymouth theme assets & update GNOME dconf/icon caches
RUN set -eux; \
    chmod 0755 \
      /usr/lib/qynvix/qynvix-hw-detect.sh \
      /usr/lib/qynvix/qynvix-switch-nvidia.sh \
      /usr/lib/qynvix/qynvix-welcome.py \
      /usr/lib/systemd/system-sleep/qynvix-resume-fix.sh \
      /usr/bin/qynvix-welcome \
      /usr/bin/qynvix-doctor; \
    chmod 0644 /usr/lib/systemd/system/qynvix-hw-detect.service; \
    if [ -d /usr/share/plymouth/themes/spinner ]; then \
      cp -an /usr/share/plymouth/themes/spinner/*.png /usr/share/plymouth/themes/qynvix/ || true; \
    fi; \
    plymouth-set-default-theme qynvix; \
    dconf update; \
    gtk-update-icon-cache -f -t /usr/share/icons/hicolor || true

# 4. Rebuild universal (--no-hostonly) initramfs with QYNVIX Plymouth splash + laptop storage/bus drivers
RUN set -eux; \
    for moddir in /usr/lib/modules/*; do \
      [ -d "${moddir}" ] || continue; \
      kver="$(basename "${moddir}")"; \
      echo "Rebuilding QYNVIX initramfs for kernel ${kver}..."; \
      DRACUT_NO_XATTR=1 dracut --no-hostonly --force --add plymouth "${moddir}/initramfs.img" "${kver}"; \
    done

# 5. Enable core security, power, connectivity, firmware, and automatic atomic update services
RUN set -eux; \
    systemctl enable \
      firewalld.service \
      tuned.service \
      bluetooth.service \
      ModemManager.service \
      fwupd-refresh.timer \
      bootc-fetch-apply-updates.timer \
      qynvix-hw-detect.service

# 6. Enforce 100% pure QYNVIX OS Identity (scrub all upstream OS names & logos from runtime)
RUN set -eux; \
    ln -sf ../usr/lib/os-release /etc/os-release; \
    printf 'QYNVIX OS 1.0 (Aurora)\n' > /usr/lib/system-release; \
    ln -sf ../usr/lib/system-release /etc/system-release; \
    printf 'cpe:/o:qynvix:qynvix:1.0\n' > /usr/lib/system-release-cpe; \
    ln -sf ../usr/lib/system-release-cpe /etc/system-release-cpe; \
    printf 'QYNVIX OS 1.0 (Aurora) \\S\nKernel \\r on \\m (\\l)\n\n' > /usr/lib/issue; \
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
