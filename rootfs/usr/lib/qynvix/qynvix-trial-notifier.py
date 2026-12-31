#!/usr/bin/env python3
"""
QYNVIX Trial Notifier & Safe Expiration Guard (GTK4 + Libadwaita)
- Active Trial (>30 days left): Silent background exit (shown cleanly in QYNVIX Welcome).
- Expiring Soon (<=30 days left): Shows a polite desktop reminder dialog.
- Expired (0 days left after 1278 days): Shows fullscreen non-destructive QYNVIX Trial
  Expired notice with safe Power Off / Reboot controls (never deletes user data).
"""

import json
import subprocess
import sys
from pathlib import Path

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Adw, Gio, Gtk  # noqa: E402

TRIAL_FILE = Path("/var/lib/qynvix/trial.json")


def read_trial():
    try:
        if TRIAL_FILE.exists():
            return json.loads(TRIAL_FILE.read_text(encoding="utf-8"))
    except Exception:
        pass
    return None


class TrialDialogApp(Adw.Application):
    def __init__(self, trial_data):
        super().__init__(application_id="org.qynvix.TrialGuard", flags=Gio.ApplicationFlags.FLAGS_NONE)
        self.trial = trial_data

    def do_activate(self):
        status = self.trial.get("status", "active")
        days_left = self.trial.get("days_remaining", 1278)
        exp_date = self.trial.get("expiry_date_utc", "unknown")

        win = Adw.ApplicationWindow(application=self, title="QYNVIX Trial")
        win.set_default_size(560, 380)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=16)
        box.set_margin_top(32)
        box.set_margin_bottom(32)
        box.set_margin_start(32)
        box.set_margin_end(32)
        box.set_valign(Gtk.Align.CENTER)
        box.set_halign(Gtk.Align.CENTER)

        icon = Gtk.Image.new_from_icon_name("org.qynvix.Welcome")
        icon.set_pixel_size(84)
        box.append(icon)

        if status == "expired":
            win.fullscreen()
            win.set_deletable(False)
            title = Gtk.Label(label="QYNVIX 1278-Day Trial Has Ended")
            title.add_css_class("title-1")
            box.append(title)

            body = Gtk.Label(
                label=(
                    f"Your 1278-day QYNVIX Trial period ended on {exp_date}.\n\n"
                    "All of your personal files remain completely safe and untouched.\n"
                    "Please install a valid QYNVIX activation license (/etc/qynvix/license.key) "
                    "or upgrade to the full QYNVIX release to continue."
                )
            )
            body.set_wrap(True)
            body.set_justify(Gtk.Justification.CENTER)
            box.append(body)

            btn_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
            btn_box.set_halign(Gtk.Align.CENTER)

            reboot_btn = Gtk.Button(label="Restart Computer")
            reboot_btn.connect("clicked", lambda *_: subprocess.Popen(["systemctl", "reboot"]))
            btn_box.append(reboot_btn)

            poweroff_btn = Gtk.Button(label="Power Off")
            poweroff_btn.add_css_class("destructive-action")
            poweroff_btn.connect("clicked", lambda *_: subprocess.Popen(["systemctl", "poweroff"]))
            btn_box.append(poweroff_btn)
            box.append(btn_box)
        else:
            title = Gtk.Label(label=f"QYNVIX Trial — {days_left} Days Remaining")
            title.add_css_class("title-2")
            box.append(title)

            body = Gtk.Label(
                label=(
                    f"Your 1278-day QYNVIX Trial will end on {exp_date}.\n"
                    "Please back up your files or activate QYNVIX before expiration."
                )
            )
            body.set_wrap(True)
            body.set_justify(Gtk.Justification.CENTER)
            box.append(body)

            ok_btn = Gtk.Button(label="Continue to QYNVIX")
            ok_btn.add_css_class("suggested-action")
            ok_btn.set_halign(Gtk.Align.CENTER)
            ok_btn.connect("clicked", lambda *_: win.close())
            box.append(ok_btn)

        win.set_content(box)
        win.present()


def main():
    trial = read_trial()
    if not trial:
        return 0
    status = trial.get("status", "active")
    if status in ("activated", "active"):
        return 0
    app = TrialDialogApp(trial)
    return app.run([sys.argv[0]])


if __name__ == "__main__":
    sys.exit(main())
