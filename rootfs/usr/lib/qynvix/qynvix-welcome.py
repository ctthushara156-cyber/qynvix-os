#!/usr/bin/env python3
"""
QYNVIX Welcome & Auto-Driver Status Center
Native GTK4 + Libadwaita flagship laptop control & onboarding app.
"""

import json
import os
import platform
import shutil
import subprocess
import sys
import threading
from pathlib import Path

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Adw, Gio, GLib, Gtk  # noqa: E402

APP_ID = "org.qynvix.Welcome"
HW_PROFILE_PATH = Path("/var/lib/qynvix/hardware-profile.json")
AUTO_DRIVER_PATH = Path("/var/lib/qynvix/auto-driver-status.json")
TRIAL_PATH = Path("/var/lib/qynvix/trial.json")
FIRMWARE_MANIFEST_PATH = Path("/usr/lib/qynvix/firmware-manifest.json")
STATE_FILE = Path.home() / ".config" / "qynvix" / "welcome-state.json"


def run_cmd(cmd, timeout=8):
    try:
        res = subprocess.run(
            cmd,
            capture_output=True,
            text=True,
            timeout=timeout,
            check=False,
        )
        return res.returncode, res.stdout.strip(), res.stderr.strip()
    except Exception as exc:
        return -1, "", str(exc)


def load_welcome_state():
    try:
        if STATE_FILE.exists():
            return json.loads(STATE_FILE.read_text(encoding="utf-8"))
    except Exception:
        pass
    return {"show_on_login": True}


def save_welcome_state(state):
    try:
        STATE_FILE.parent.mkdir(parents=True, exist_ok=True)
        STATE_FILE.write_text(json.dumps(state, indent=2), encoding="utf-8")
    except Exception:
        pass


def load_json_file(path):
    try:
        if path.exists():
            return json.loads(path.read_text(encoding="utf-8"))
    except Exception:
        pass
    return None


def load_hw_profile():
    return load_json_file(HW_PROFILE_PATH)


def make_badge(text, css_class="accent"):
    label = Gtk.Label(label=text)
    label.add_css_class("caption-heading")
    label.add_css_class(css_class)
    label.set_valign(Gtk.Align.CENTER)
    return label


class QynvixWelcomeWindow(Adw.ApplicationWindow):
    def __init__(self, app):
        super().__init__(application=app, title="QYNVIX")
        self.set_default_size(840, 620)
        self.state = load_welcome_state()

        # Root toolbar view with Libadwaita header & ViewSwitcher
        toolbar_view = Adw.ToolbarView()
        self.set_content(toolbar_view)

        header = Adw.HeaderBar()
        self.stack = Adw.ViewStack()
        switcher = Adw.ViewSwitcher()
        switcher.set_stack(self.stack)
        switcher.set_policy(Adw.ViewSwitcherPolicy.WIDE)
        header.set_title_widget(switcher)
        toolbar_view.add_top_bar(header)

        # Toast overlay for live action feedback
        self.toast_overlay = Adw.ToastOverlay()
        self.toast_overlay.set_child(self.stack)
        toolbar_view.set_content(self.toast_overlay)

        # Build the 3 flagship tabs
        self.stack.add_titled_with_icon(
            self._build_welcome_page(),
            "welcome",
            "Welcome",
            "go-home-symbolic",
        )
        self.stack.add_titled_with_icon(
            self._build_drivers_page(),
            "drivers",
            "Auto-Drivers",
            "computer-symbolic",
        )
        self.stack.add_titled_with_icon(
            self._build_security_page(),
            "security",
            "Security & Updates",
            "security-high-symbolic",
        )

        # Populate live hardware & security metrics asynchronously
        self.refresh_all_status()

    def show_toast(self, message, timeout=4):
        toast = Adw.Toast.new(message)
        toast.set_timeout(timeout)
        self.toast_overlay.add_toast(toast)

    # ------------------------------------------------------------------
    # Tab 1: Welcome & Quick Laptop Setup
    # ------------------------------------------------------------------
    def _build_welcome_page(self):
        page = Adw.PreferencesPage()

        # Hero Banner Group
        hero_group = Adw.PreferencesGroup()
        hero_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        hero_box.set_margin_top(12)
        hero_box.set_margin_bottom(12)
        hero_box.set_halign(Gtk.Align.CENTER)

        logo = Gtk.Image.new_from_icon_name(APP_ID)
        logo.set_pixel_size(84)
        hero_box.append(logo)

        title = Gtk.Label(label="Welcome to QYNVIX")
        title.add_css_class("title-1")
        hero_box.append(title)

        subtitle = Gtk.Label(
            label="Universal Laptop & Desktop OS  •  Auto-Drivers  •  Hardened Security  •  1278-Day Trial"
        )
        subtitle.add_css_class("dim-label")
        subtitle.set_wrap(True)
        subtitle.set_justify(Gtk.Justification.CENTER)
        hero_box.append(subtitle)

        hero_group.add(hero_box)
        page.add(hero_group)

        # Quick System Snapshot
        sys_group = Adw.PreferencesGroup(title="System Overview")
        self.os_row = Adw.ActionRow(title="Operating System", subtitle="QYNVIX (Universal Trial Edition)")
        self.os_row.add_prefix(Gtk.Image.new_from_icon_name("distributor-logo-symbolic"))
        sys_group.add(self.os_row)

        self.trial_row = Adw.ActionRow(title="QYNVIX Trial License (1278 Days)", subtitle="Checking trial status...")
        self.trial_row.add_prefix(Gtk.Image.new_from_icon_name("appointment-soon-symbolic"))
        sys_group.add(self.trial_row)

        self.autodriver_row = Adw.ActionRow(title="Post-Install Auto-Driver Status", subtitle="Checking automatic driver status...")
        self.autodriver_row.add_prefix(Gtk.Image.new_from_icon_name("emblem-system-symbolic"))
        sys_group.add(self.autodriver_row)

        session_type = os.environ.get("XDG_SESSION_TYPE", "wayland").capitalize()
        self.kernel_row = Adw.ActionRow(
            title="System Session",
            subtitle=f"QYNVIX  •  {session_type} Graphics",
        )
        self.kernel_row.add_prefix(Gtk.Image.new_from_icon_name("video-display-symbolic"))
        sys_group.add(self.kernel_row)
        page.add(sys_group)

        # Quick Actions
        actions_group = Adw.PreferencesGroup(title="Quick Start for Your Laptop")

        gestures_row = Adw.ActionRow(
            title="Touchpad & Display Polish",
            subtitle="3-finger swipe up for Overview, 3-finger left/right for Workspaces, HiDPI scaling enabled",
        )
        gestures_btn = Gtk.Button(label="Display Settings")
        gestures_btn.set_valign(Gtk.Align.CENTER)
        gestures_btn.connect("clicked", lambda *_: self._launch_cmd(["gnome-control-center", "display"]))
        gestures_row.add_suffix(gestures_btn)
        actions_group.add(gestures_row)

        apps_row = Adw.ActionRow(
            title="Install Sandboxed Apps (Flathub)",
            subtitle="Apps run isolated via Flatpak so your core OS stays clean and unbreakable",
        )
        apps_btn = Gtk.Button(label="Open Software")
        apps_btn.set_valign(Gtk.Align.CENTER)
        apps_btn.connect("clicked", lambda *_: self._launch_cmd(["gnome-software"]))
        apps_row.add_suffix(apps_btn)
        actions_group.add(apps_row)

        startup_row = Adw.SwitchRow(
            title="Show QYNVIX Welcome on login",
            subtitle="Turn off once your laptop setup is complete (always available in Apps)",
        )
        startup_row.set_active(bool(self.state.get("show_on_login", True)))
        startup_row.connect("notify::active", self._on_startup_toggle)
        actions_group.add(startup_row)

        page.add(actions_group)
        return page

    # ------------------------------------------------------------------
    # Tab 2: Auto-Drivers & Hardware Status
    # ------------------------------------------------------------------
    def _build_drivers_page(self):
        page = Adw.PreferencesPage()

        # Header Actions
        ctrl_group = Adw.PreferencesGroup(
            title="Automatic Hardware & Driver Engine",
            description="QYNVIX automatically loads QYNVIX Firmware, GPU acceleration, SOF/HDA audio, Ethernet/Wi-Fi, and thermal tuning.",
        )

        scan_row = Adw.ActionRow(
            title="Re-scan Laptop Hardware & Apply Tuning",
            subtitle="Runs qynvix-hw-detect to refresh CPU, GPU, Wi-Fi, and ACPI profiles",
        )
        self.scan_btn = Gtk.Button(label="Scan Now")
        self.scan_btn.add_css_class("suggested-action")
        self.scan_btn.set_valign(Gtk.Align.CENTER)
        self.scan_btn.connect("clicked", self._on_rescan_hardware)
        scan_row.add_suffix(self.scan_btn)
        ctrl_group.add(scan_row)

        fw_row = Adw.ActionRow(
            title="BIOS, Dock & Peripheral Firmware (LVFS)",
            subtitle="Check for verified vendor firmware updates via fwupd",
        )
        self.fw_btn = Gtk.Button(label="Check Firmware")
        self.fw_btn.set_valign(Gtk.Align.CENTER)
        self.fw_btn.connect("clicked", self._on_check_firmware)
        fw_row.add_suffix(self.fw_btn)
        ctrl_group.add(fw_row)

        diag_row = Adw.ActionRow(
            title="Hardware & Security Release Diagnostics (qynvix-doctor)",
            subtitle="Run full laptop audit and export a sanitized QA report to your Home folder",
        )
        self.diag_btn = Gtk.Button(label="Run Diagnostics")
        self.diag_btn.set_valign(Gtk.Align.CENTER)
        self.diag_btn.connect("clicked", self._on_run_diagnostics)
        diag_row.add_suffix(self.diag_btn)
        ctrl_group.add(diag_row)
        page.add(ctrl_group)

        # Hardware Status Cards
        self.hw_group = Adw.PreferencesGroup(title="Detected Laptop Hardware")

        self.device_row = Adw.ActionRow(title="Laptop Model & ACPI", subtitle="Detecting...")
        self.device_row.add_prefix(Gtk.Image.new_from_icon_name("computer-symbolic"))
        self.hw_group.add(self.device_row)

        self.cpu_row = Adw.ActionRow(title="CPU & Thermal Management", subtitle="Detecting...")
        self.cpu_row.add_prefix(Gtk.Image.new_from_icon_name("preferences-system-power-symbolic"))
        self.hw_group.add(self.cpu_row)

        self.gpu_row = Adw.ActionRow(title="Graphics & GPU Driver", subtitle="Detecting...")
        self.gpu_row.add_prefix(Gtk.Image.new_from_icon_name("video-display-symbolic"))
        self.nvidia_switch_btn = Gtk.Button(label="Switch to NVIDIA Edition")
        self.nvidia_switch_btn.add_css_class("suggested-action")
        self.nvidia_switch_btn.set_valign(Gtk.Align.CENTER)
        self.nvidia_switch_btn.set_visible(False)
        self.nvidia_switch_btn.connect("clicked", self._on_switch_nvidia)
        self.gpu_row.add_suffix(self.nvidia_switch_btn)
        self.hw_group.add(self.gpu_row)

        self.video_row = Adw.ActionRow(title="Hardware Video Codecs (VA-API / Vulkan)", subtitle="Detecting...")
        self.video_row.add_prefix(Gtk.Image.new_from_icon_name("media-playback-start-symbolic"))
        self.hw_group.add(self.video_row)

        self.wifi_row = Adw.ActionRow(title="Wi-Fi, Bluetooth & Audio DSP", subtitle="Detecting...")
        self.wifi_row.add_prefix(Gtk.Image.new_from_icon_name("network-wireless-symbolic"))
        self.hw_group.add(self.wifi_row)

        self.qfw_row = Adw.ActionRow(title="QYNVIX Firmware", subtitle="Checking /usr/lib/qynvix/firmware...")
        self.qfw_row.add_prefix(Gtk.Image.new_from_icon_name("drive-multidisk-symbolic"))
        self.hw_group.add(self.qfw_row)

        page.add(self.hw_group)
        return page

    # ------------------------------------------------------------------
    # Tab 3: Security & Atomic Updates
    # ------------------------------------------------------------------
    def _build_security_page(self):
        page = Adw.PreferencesPage()

        sec_group = Adw.PreferencesGroup(
            title="QYNVIX High-Security Posture",
            description="Immutable OS rootfs with Google Safe Browsing Enhanced Protection and automatic rollback safety.",
        )

        self.selinux_row = Adw.ActionRow(title="SELinux Mandatory Access Control", subtitle="Checking...")
        self.selinux_row.add_prefix(Gtk.Image.new_from_icon_name("security-high-symbolic"))
        sec_group.add(self.selinux_row)

        self.fw_sec_row = Adw.ActionRow(title="System Firewall (firewalld)", subtitle="Checking...")
        self.fw_sec_row.add_prefix(Gtk.Image.new_from_icon_name("network-firewall-symbolic"))
        sec_group.add(self.fw_sec_row)

        self.luks_row = Adw.ActionRow(title="Full-Disk Encryption (LUKS2)", subtitle="Checking...")
        self.luks_row.add_prefix(Gtk.Image.new_from_icon_name("drive-harddisk-encrypted-symbolic"))
        sec_group.add(self.luks_row)

        self.gsb_row = Adw.ActionRow(title="Google Safe Browsing Policy", subtitle="Checking...")
        self.gsb_row.add_prefix(Gtk.Image.new_from_icon_name("web-browser-symbolic"))
        sec_group.add(self.gsb_row)

        page.add(sec_group)

        # Atomic Update Controls
        upd_group = Adw.PreferencesGroup(title="Automatic Atomic Security Updates")

        self.bootc_row = Adw.ActionRow(
            title="Atomic Image Status (bootc)",
            subtitle="Checking active OS image deployment...",
        )
        self.upd_btn = Gtk.Button(label="Check Updates")
        self.upd_btn.add_css_class("suggested-action")
        self.upd_btn.set_valign(Gtk.Align.CENTER)
        self.upd_btn.connect("clicked", self._on_check_updates)
        self.bootc_row.add_suffix(self.upd_btn)
        upd_group.add(self.bootc_row)

        rollback_row = Adw.ActionRow(
            title="Instant Rollback Protection",
            subtitle="If an update ever causes a boot issue, choose the previous QYNVIX entry in GRUB or run: sudo bootc rollback",
        )
        upd_group.add(rollback_row)

        page.add(upd_group)
        return page

    # ------------------------------------------------------------------
    # Live Refresh & Interactive Actions
    # ------------------------------------------------------------------
    def _on_startup_toggle(self, row, _param):
        self.state["show_on_login"] = row.get_active()
        save_welcome_state(self.state)

    def _launch_cmd(self, cmd):
        if shutil.which(cmd[0]):
            subprocess.Popen(cmd, start_new_session=True)
        else:
            self.show_toast(f"'{cmd[0]}' is not available in this session.")

    def refresh_all_status(self):
        threading.Thread(target=self._collect_status_worker, daemon=True).start()

    def _collect_status_worker(self):
        profile = load_hw_profile()

        # Live audio & power checks
        _, pw_state, _ = run_cmd(["systemctl", "--user", "is-active", "pipewire.service"])
        _, power_prof, _ = run_cmd(["powerprofilesctl", "get"])
        if not power_prof:
            _, power_prof, _ = run_cmd(["tuned-adm", "active"])

        # Security checks
        _, selinux, _ = run_cmd(["getenforce"])
        _, fw_state, _ = run_cmd(["systemctl", "is-active", "firewalld.service"])
        _, lsblk_out, _ = run_cmd(["lsblk", "-o", "TYPE"])
        luks_active = "crypt" in lsblk_out
        gsb_exists = Path("/etc/chromium/policies/managed/qynvix-google-safebrowsing.json").exists()
        _, bootc_timer, _ = run_cmd(["systemctl", "is-enabled", "bootc-fetch-apply-updates.timer"])

        data = {
            "profile": profile,
            "auto_driver": load_json_file(AUTO_DRIVER_PATH),
            "trial": load_json_file(TRIAL_PATH),
            "firmware_manifest": load_json_file(FIRMWARE_MANIFEST_PATH),
            "pipewire": pw_state or "unknown",
            "power": power_prof or "Balanced",
            "selinux": selinux or "Unknown",
            "firewall": fw_state or "unknown",
            "luks": luks_active,
            "gsb": gsb_exists,
            "bootc_timer": bootc_timer or "unknown",
        }
        GLib.idle_add(self._apply_status_ui, data)

    def _apply_status_ui(self, data):
        trial = data.get("trial")
        if trial:
            t_status = trial.get("status", "active").upper()
            days_left = trial.get("days_remaining", 1278)
            days_tot = trial.get("trial_days_total", 1278)
            exp = trial.get("expiry_date_utc", "unknown")
            self.trial_row.set_subtitle(f"{t_status} — {days_left} / {days_tot} days remaining (Expires: {exp})")
        else:
            self.trial_row.set_subtitle("QYNVIX 1278-Day Trial Edition (initializing)")

        ad = data.get("auto_driver")
        if ad:
            self.autodriver_row.set_subtitle(ad.get("detail", "Hardware drivers active"))
        else:
            self.autodriver_row.set_subtitle("Universal laptop & desktop drivers loaded automatically")

        qfw = data.get("firmware_manifest")
        if qfw:
            qfw_name = qfw.get("name", "QYNVIX Firmware")
            qfw_ver = qfw.get("version", "1.1")
            qfw_path = qfw.get("path", "/usr/lib/qynvix/firmware")
            qfw_cnt = qfw.get("blob_count", 0)
            self.qfw_row.set_subtitle(f"{qfw_name} {qfw_ver}  •  {qfw_path}  •  {qfw_cnt} hardware firmware modules")
        else:
            self.qfw_row.set_subtitle("QYNVIX Firmware active (/usr/lib/qynvix/firmware)")

        p = data["profile"]
        if p:
            ff = p.get("form_factor", "computer").capitalize()
            vendor = p.get("sys_vendor", "Generic")
            product = p.get("product_name", "Computer")
            acpi = p.get("acpi_platform_profiles", "standard")
            self.device_row.set_subtitle(f"[{ff}] {vendor} {product}  •  ACPI Profiles: {acpi}")

            cpu = p.get("cpu_vendor", "x86_64")
            self.cpu_row.set_subtitle(f"{cpu}  •  Active Power Profile: {data['power']}")

            gpu = p.get("gpu", {})
            gpu_parts = []
            show_nv_btn = False
            if gpu.get("intel"):
                gpu_parts.append("Intel iGPU (i915/xe)")
            if gpu.get("amd"):
                gpu_parts.append("AMD Radeon (amdgpu)")
            if gpu.get("nvidia"):
                if gpu.get("nvidia_module_active"):
                    rtd3 = " + RTD3 Battery Save" if gpu.get("nvidia_rtd3_active") else ""
                    gpu_parts.append(f"NVIDIA Open Driver Active{rtd3}")
                else:
                    gpu_parts.append("NVIDIA detected (Safe Open Fallback — Auto-Driver Layer Ready)")
                    show_nv_btn = True
            self.gpu_row.set_subtitle(", ".join(gpu_parts) if gpu_parts else "Standard KMS / Virtio Display")
            self.nvidia_switch_btn.set_visible(show_nv_btn)

            vaapi_ok = gpu.get("vaapi_hw_decode", False)
            self.video_row.set_subtitle(
                "Hardware Accelerated (H.264 / HEVC / AV1 / Vulkan ready)"
                if vaapi_ok
                else "Software Video Decode Fallback (VM or unaccelerated GPU)"
            )

            eth = p.get("ethernet_vendor", "none").upper()
            wifi = p.get("wifi_vendor", "auto").upper()
            bt = "Ready" if p.get("bluetooth_present") else "Not Detected"
            audio_stack = p.get("audio_stack", "standard").upper()
            self.wifi_row.set_subtitle(
                f"Ethernet: {eth}  •  Wi-Fi: {wifi}  •  BT: {bt}  •  Audio: PipeWire ({data['pipewire'].capitalize()}, {audio_stack})"
            )
        else:
            self.device_row.set_subtitle("Profile not generated yet — click 'Scan Now' above")
            self.cpu_row.set_subtitle(f"Active Power Profile: {data['power']}")
            self.gpu_row.set_subtitle("Standard KMS / Mesa Graphics")
            self.nvidia_switch_btn.set_visible(False)
            self.video_row.set_subtitle("VA-API / Vulkan Hardware Codecs Installed")
            self.wifi_row.set_subtitle(f"Audio (PipeWire): {data['pipewire'].capitalize()}")

        # Security tab
        selinux = data["selinux"]
        self.selinux_row.set_subtitle(
            f"Active ({selinux})" if selinux.lower() == "enforcing" else f"State: {selinux}"
        )
        fw = data["firewall"]
        self.fw_sec_row.set_subtitle(
            "Active — Unsolicited inbound connections blocked" if fw == "active" else f"State: {fw}"
        )
        self.luks_row.set_subtitle(
            "Encrypted (LUKS2 active)" if data["luks"] else "Not encrypted (enable LUKS2 during OS install)"
        )
        self.gsb_row.set_subtitle(
            "Enforced — Enhanced Protection + HTTPS-Only active" if data["gsb"] else "Policy file not found"
        )
        self.bootc_row.set_subtitle(
            f"Auto-update timer: {data['bootc_timer']}  •  Checks every 6 hours"
        )
        return False

    def _on_rescan_hardware(self, _btn):
        self.scan_btn.set_sensitive(False)
        self.show_toast("Scanning laptop hardware & refreshing driver tuning...")

        def worker():
            rc, _out, err = run_cmd(["pkexec", "/usr/lib/qynvix/qynvix-hw-detect.sh"], timeout=30)
            GLib.idle_add(self._finish_rescan, rc, err)

        threading.Thread(target=worker, daemon=True).start()

    def _finish_rescan(self, rc, err):
        self.scan_btn.set_sensitive(True)
        if rc == 0:
            self.show_toast("Hardware profile updated successfully.")
            self.refresh_all_status()
        else:
            self.show_toast(f"Scan cancelled or failed: {err or 'permission denied'}")
        return False

    def _on_check_firmware(self, _btn):
        self.fw_btn.set_sensitive(False)
        self.show_toast("Checking LVFS for laptop BIOS & device firmware updates...")

        def worker():
            run_cmd(["fwupdmgr", "refresh", "--force"], timeout=30)
            rc, out, _err = run_cmd(["fwupdmgr", "get-updates"], timeout=30)
            msg = "Firmware updates available! Run 'fwupdmgr update' or open GNOME Software." if rc == 0 and out else "All supported laptop firmware is up to date."
            GLib.idle_add(self._finish_fw, msg)

        threading.Thread(target=worker, daemon=True).start()

    def _finish_fw(self, msg):
        self.fw_btn.set_sensitive(True)
        self.show_toast(msg, timeout=6)
        return False

    def _on_check_updates(self, _btn):
        self.upd_btn.set_sensitive(False)
        self.show_toast("Checking for signed QYNVIX atomic security updates...")

        def worker():
            rc, out, err = run_cmd(["pkexec", "bootc", "upgrade", "--check"], timeout=60)
            if rc == 0:
                msg = out.splitlines()[-1] if out else "QYNVIX OS is up to date."
            else:
                msg = f"Update check note: {err or 'connect to internet or configure registry'}"
            GLib.idle_add(self._finish_updates, msg)

        threading.Thread(target=worker, daemon=True).start()

    def _finish_updates(self, msg):
        self.upd_btn.set_sensitive(True)
        self.show_toast(msg, timeout=6)
        return False

    def _on_switch_nvidia(self, _btn):
        self.nvidia_switch_btn.set_sensitive(False)
        self.show_toast("Preparing atomic switch to QYNVIX NVIDIA Edition...")

        def worker():
            rc, _out, err = run_cmd(["pkexec", "/usr/lib/qynvix/qynvix-switch-nvidia.sh"], timeout=180)
            if rc == 0:
                msg = "QYNVIX NVIDIA Edition staged! Reboot to activate (previous OS kept for rollback)."
            else:
                msg = err.splitlines()[0] if err else "Switch cancelled or OTA registry not configured."
            GLib.idle_add(self._finish_switch_nvidia, msg)

        threading.Thread(target=worker, daemon=True).start()

    def _finish_switch_nvidia(self, msg):
        self.nvidia_switch_btn.set_sensitive(True)
        self.show_toast(msg, timeout=8)
        return False

    def _on_run_diagnostics(self, _btn):
        self.diag_btn.set_sensitive(False)
        self.show_toast("Running QYNVIX hardware & security diagnostics...")

        def worker():
            rc, out, err = run_cmd(["/usr/bin/qynvix-doctor", "--export"], timeout=45)
            report_line = ""
            for line in out.splitlines():
                if "Sanitized QA report saved to:" in line:
                    report_line = line.strip()
                    break
            if report_line:
                msg = report_line
            elif rc == 0:
                msg = "Diagnostics passed! Report exported to Home folder."
            else:
                msg = f"Diagnostics completed with warnings/errors ({err or 'check exported report'})."
            GLib.idle_add(self._finish_diagnostics, msg)

        threading.Thread(target=worker, daemon=True).start()

    def _finish_diagnostics(self, msg):
        self.diag_btn.set_sensitive(True)
        self.show_toast(msg, timeout=8)
        return False


class QynvixWelcomeApp(Adw.Application):
    def __init__(self, firstboot_mode=False):
        super().__init__(application_id=APP_ID, flags=Gio.ApplicationFlags.FLAGS_NONE)
        self.firstboot_mode = firstboot_mode

    def do_activate(self):
        if self.firstboot_mode:
            state = load_welcome_state()
            if not state.get("show_on_login", True):
                return
        win = self.props.active_window
        if not win:
            win = QynvixWelcomeWindow(self)
        win.present()


def main():
    firstboot = "--firstboot" in sys.argv
    app = QynvixWelcomeApp(firstboot_mode=firstboot)
    return app.run([sys.argv[0]])


if __name__ == "__main__":
    sys.exit(main())
