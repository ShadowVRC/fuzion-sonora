#!/usr/bin/env python3
"""ArcOS Sonora Installer — simple Cutefish-inspired step-by-step OS installer.

   arcos-installer             launch the graphical installer
   arcos-installer --dry-run   preview the full flow without touching any disk
"""
import json
import os
import re
import subprocess
import sys
import threading

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Adw, Gdk, Gio, GLib, Gtk  # noqa: E402

DRY_RUN = "--dry-run" in sys.argv

LANGUAGES = [
    ("English (US)", "en_US.UTF-8"),
    ("English (UK)", "en_GB.UTF-8"),
    ("Spanish", "es_ES.UTF-8"),
    ("French", "fr_FR.UTF-8"),
    ("German", "de_DE.UTF-8"),
    ("Portuguese (Brazil)", "pt_BR.UTF-8"),
    ("Japanese", "ja_JP.UTF-8"),
    ("Korean", "ko_KR.UTF-8"),
    ("Chinese (Simplified)", "zh_CN.UTF-8"),
]

COMMON_TIMEZONES = [
    "UTC", "America/New_York", "America/Chicago", "America/Denver",
    "America/Los_Angeles", "America/Toronto", "America/Sao_Paulo",
    "Europe/London", "Europe/Paris", "Europe/Berlin", "Europe/Madrid",
    "Europe/Amsterdam", "Europe/Stockholm", "Africa/Cairo",
    "Africa/Johannesburg", "Asia/Dubai", "Asia/Kolkata", "Asia/Bangkok",
    "Asia/Singapore", "Asia/Tokyo", "Asia/Seoul", "Australia/Sydney",
    "Pacific/Auckland",
]

CSS = b"""
.arcos-title { font-size: 26px; font-weight: 700; }
.arcos-sub { opacity: 0.72; font-size: 13px; }
.arcos-accent-btn {
    background: #F28A7B;
    color: #171A27;
    font-weight: 600;
    border-radius: 14px;
    padding: 8px 22px;
}
.arcos-accent-btn:hover { background: #D96F64; }
.arcos-card {
    border-radius: 16px;
    padding: 12px 16px;
}
"""


def detect_timezone():
    try:
        link = os.readlink("/etc/localtime")
        if "/zoneinfo/" in link:
            return link.split("/zoneinfo/", 1)[1]
    except OSError:
        pass
    return "UTC"


def list_disks():
    """Return real block disks from lsblk (excluding loop, rom, ram)."""
    try:
        out = subprocess.check_output(
            ["lsblk", "-d", "-J", "-o", "NAME,SIZE,MODEL,TRAN,TYPE,RM"],
            text=True, timeout=5,
        )
        data = json.loads(out)
        disks = []
        for dev in data.get("blockdevices", []):
            if dev.get("type") != "disk":
                continue
            name = dev.get("name", "")
            if not name or name.startswith(("loop", "sr", "ram", "zram")):
                continue
            disks.append({
                "path": f"/dev/{name}",
                "size": dev.get("size", "?"),
                "model": (dev.get("model") or "Disk").strip(),
                "tran": (dev.get("tran") or "").upper(),
                "removable": bool(dev.get("rm")),
            })
        return disks
    except Exception:
        return []


def slugify_user(full_name):
    s = re.sub(r"[^a-z0-9_-]", "", full_name.lower().replace(" ", ""))
    return s[:24] or "user"


class InstallerWindow(Adw.ApplicationWindow):
    def __init__(self, app):
        super().__init__(application=app, title="Install ArcOS Sonora")
        self.set_default_size(760, 560)
        self.set_resizable(False)

        self.locale = "en_US.UTF-8"
        self.timezone = detect_timezone()
        self.selected_disk = None
        self.full_name = ""
        self.username = ""
        self.hostname = "arcos-sonora"
        self.password = ""

        # Styling
        provider = Gtk.CssProvider()
        provider.load_from_data(CSS)
        Gtk.StyleContext.add_provider_for_display(
            Gdk.Display.get_default(), provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
        )

        outer = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(outer)

        # Clean header bar
        header = Adw.HeaderBar()
        header.set_show_end_title_buttons(True)
        header.set_title_widget(Adw.WindowTitle(
            title="Install ArcOS Sonora",
            subtitle="Preview mode (no disk changes)" if DRY_RUN else "By Fuzion",
        ))
        outer.append(header)

        # Wizard stack
        self.stack = Gtk.Stack()
        self.stack.set_transition_type(Gtk.StackTransitionType.SLIDE_LEFT_RIGHT)
        self.stack.set_transition_duration(220)
        self.stack.set_vexpand(True)
        outer.append(self.stack)

        self.pages = ["welcome", "timezone", "disk", "account", "summary", "installing", "done"]
        self.build_welcome()
        self.build_timezone()
        self.build_disk()
        self.build_account()
        self.build_summary()
        self.build_installing()
        self.build_done()

        # Bottom navigation bar
        self.nav_bar = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        self.nav_bar.set_margin_start(24)
        self.nav_bar.set_margin_end(24)
        self.nav_bar.set_margin_top(12)
        self.nav_bar.set_margin_bottom(20)

        self.back_btn = Gtk.Button(label="Back")
        self.back_btn.connect("clicked", self.go_back)
        self.nav_bar.append(self.back_btn)

        spacer = Gtk.Box()
        spacer.set_hexpand(True)
        self.nav_bar.append(spacer)

        self.step_label = Gtk.Label()
        self.step_label.add_css_class("arcos-sub")
        self.nav_bar.append(self.step_label)

        spacer2 = Gtk.Box()
        spacer2.set_hexpand(True)
        self.nav_bar.append(spacer2)

        self.next_btn = Gtk.Button(label="Continue")
        self.next_btn.add_css_class("arcos-accent-btn")
        self.next_btn.connect("clicked", self.go_next)
        self.nav_bar.append(self.next_btn)

        outer.append(self.nav_bar)
        self.show_page(0)

    def _wrap_page(self, child):
        clamp = Adw.Clamp()
        clamp.set_maximum_size(560)
        clamp.set_margin_top(28)
        clamp.set_margin_bottom(12)
        clamp.set_margin_start(24)
        clamp.set_margin_end(24)
        clamp.set_child(child)
        return clamp

    # ---------------- 1. Welcome ----------------
    def build_welcome(self):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=18)
        box.set_valign(Gtk.Align.CENTER)

        logo = Gtk.Image.new_from_file("/usr/share/arcos/logo/arcos-logo.svg") \
            if os.path.exists("/usr/share/arcos/logo/arcos-logo.svg") else Gtk.Image.new_from_icon_name("computer")
        logo.set_pixel_size(84)
        box.append(logo)

        title = Gtk.Label(label="Welcome to ArcOS Sonora")
        title.add_css_class("arcos-title")
        box.append(title)

        sub = Gtk.Label(label="Let's set up your computer in a few simple steps.")
        sub.add_css_class("arcos-sub")
        box.append(sub)

        grp = Adw.PreferencesGroup()
        grp.set_margin_top(14)
        self.lang_row = Adw.ComboRow(title="Language")
        model = Gtk.StringList.new([l[0] for l in LANGUAGES])
        self.lang_row.set_model(model)
        self.lang_row.set_selected(0)
        self.lang_row.connect("notify::selected", lambda r, _: setattr(self, "locale", LANGUAGES[r.get_selected()][1]))
        grp.add(self.lang_row)
        box.append(grp)

        self.stack.add_named(self._wrap_page(box), "welcome")

    # ---------------- 2. Timezone ----------------
    def build_timezone(self):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=14)
        title = Gtk.Label(label="Where are you located?")
        title.add_css_class("arcos-title")
        title.set_halign(Gtk.Align.START)
        box.append(title)

        sub = Gtk.Label(label="Used for your clock, calendar, and regional formats.")
        sub.add_css_class("arcos-sub")
        sub.set_halign(Gtk.Align.START)
        box.append(sub)

        zones = list(COMMON_TIMEZONES)
        if self.timezone not in zones:
            zones.insert(0, self.timezone)
        self.zones = zones

        grp = Adw.PreferencesGroup()
        self.tz_row = Adw.ComboRow(title="Time Zone")
        self.tz_row.set_model(Gtk.StringList.new(zones))
        self.tz_row.set_selected(zones.index(self.timezone))
        self.tz_row.connect("notify::selected", lambda r, _: setattr(self, "timezone", self.zones[r.get_selected()]))
        grp.add(self.tz_row)
        box.append(grp)

        self.stack.add_named(self._wrap_page(box), "timezone")

    # ---------------- 3. Disk ----------------
    def build_disk(self):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=14)
        title = Gtk.Label(label="Choose where to install")
        title.add_css_class("arcos-title")
        title.set_halign(Gtk.Align.START)
        box.append(title)

        sub = Gtk.Label(label="The selected disk will be erased and formatted for ArcOS Sonora.")
        sub.add_css_class("arcos-sub")
        sub.set_halign(Gtk.Align.START)
        box.append(sub)

        self.disk_group = Adw.PreferencesGroup()
        disks = list_disks()
        self.disk_radios = []
        first_radio = None
        if not disks:
            self.disk_group.add(Adw.ActionRow(
                title="No disks detected",
                subtitle="Attach a drive (or run with --dry-run to preview).",
            ))
        else:
            for d in disks:
                subtitle = f"{d['path']} · {d['size']}" + (f" · {d['tran']}" if d['tran'] else "")
                row = Adw.ActionRow(title=d["model"], subtitle=subtitle)
                radio = Gtk.CheckButton()
                if first_radio is None:
                    first_radio = radio
                    radio.set_active(True)
                    self.selected_disk = d
                else:
                    radio.set_group(first_radio)
                radio.connect("toggled", lambda btn, disk=d: setattr(self, "selected_disk", disk) if btn.get_active() else None)
                row.add_prefix(radio)
                row.set_activatable_widget(radio)
                self.disk_group.add(row)
        box.append(self.disk_group)

        self.stack.add_named(self._wrap_page(box), "disk")

    # ---------------- 4. Account ----------------
    def build_account(self):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=14)
        title = Gtk.Label(label="Create your account")
        title.add_css_class("arcos-title")
        title.set_halign(Gtk.Align.START)
        box.append(title)

        grp = Adw.PreferencesGroup()
        self.name_entry = Adw.EntryRow(title="Full Name")
        self.user_entry = Adw.EntryRow(title="Username")
        self.host_entry = Adw.EntryRow(title="Computer Name")
        self.host_entry.set_text("arcos-sonora")
        self.pass_entry = Adw.PasswordEntryRow(title="Password")
        self.pass2_entry = Adw.PasswordEntryRow(title="Confirm Password")

        self.name_entry.connect("changed", self._on_name_changed)
        for w in (self.name_entry, self.user_entry, self.host_entry, self.pass_entry, self.pass2_entry):
            grp.add(w)
        box.append(grp)

        self.account_err = Gtk.Label(label="")
        self.account_err.set_halign(Gtk.Align.START)
        box.append(self.account_err)

        self.stack.add_named(self._wrap_page(box), "account")

    def _on_name_changed(self, entry):
        if not self.user_entry.get_text():
            self.user_entry.set_text(slugify_user(entry.get_text()))

    # ---------------- 5. Summary ----------------
    def build_summary(self):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=14)
        title = Gtk.Label(label="Ready to install")
        title.add_css_class("arcos-title")
        title.set_halign(Gtk.Align.START)
        box.append(title)

        sub = Gtk.Label(label="Review your choices before installing ArcOS Sonora.")
        sub.add_css_class("arcos-sub")
        sub.set_halign(Gtk.Align.START)
        box.append(sub)

        self.summary_grp = Adw.PreferencesGroup()
        self.sum_lang = Adw.ActionRow(title="Language")
        self.sum_tz = Adw.ActionRow(title="Time Zone")
        self.sum_disk = Adw.ActionRow(title="Install Disk")
        self.sum_user = Adw.ActionRow(title="Account")
        for r in (self.sum_lang, self.sum_tz, self.sum_disk, self.sum_user):
            self.summary_grp.add(r)
        box.append(self.summary_grp)

        self.stack.add_named(self._wrap_page(box), "summary")

    # ---------------- 6. Installing ----------------
    def build_installing(self):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=18)
        box.set_valign(Gtk.Align.CENTER)

        title = Gtk.Label(label="Installing ArcOS Sonora...")
        title.add_css_class("arcos-title")
        box.append(title)

        self.install_status = Gtk.Label(label="Preparing...")
        self.install_status.add_css_class("arcos-sub")
        box.append(self.install_status)

        self.progress = Gtk.ProgressBar()
        self.progress.set_show_text(True)
        box.append(self.progress)

        self.stack.add_named(self._wrap_page(box), "installing")

    # ---------------- 7. Done ----------------
    def build_done(self):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=18)
        box.set_valign(Gtk.Align.CENTER)

        title = Gtk.Label(label="You're all set!")
        title.add_css_class("arcos-title")
        box.append(title)

        sub = Gtk.Label(label="ArcOS Sonora has been installed. Restart to start using your new system.")
        sub.add_css_class("arcos-sub")
        sub.set_wrap(True)
        sub.set_justify(Gtk.Justification.CENTER)
        box.append(sub)

        btn = Gtk.Button(label="Restart Now" if not DRY_RUN else "Close Preview")
        btn.add_css_class("arcos-accent-btn")
        btn.set_halign(Gtk.Align.CENTER)
        btn.connect("clicked", lambda _: self.close() if DRY_RUN else subprocess.Popen(["systemctl", "reboot"]))
        box.append(btn)

        self.stack.add_named(self._wrap_page(box), "done")

    # ---------------- Navigation ----------------
    def show_page(self, idx):
        self.page_idx = idx
        name = self.pages[idx]
        self.stack.set_visible_child_name(name)
        self.back_btn.set_visible(idx in (1, 2, 3, 4))
        self.next_btn.set_visible(idx < 5)
        self.step_label.set_visible(idx < 5)
        self.step_label.set_text(f"Step {idx + 1} of 5")
        self.next_btn.set_label("Install ArcOS Sonora" if idx == 4 else "Continue")
        if idx == 4:
            self.sum_lang.set_subtitle(self.locale)
            self.sum_tz.set_subtitle(self.timezone)
            self.sum_disk.set_subtitle(f"{self.selected_disk['model']} ({self.selected_disk['path']})" if self.selected_disk else "Preview disk")
            self.sum_user.set_subtitle(f"{self.full_name} (@{self.username}) · {self.hostname}")

    def go_back(self, _btn):
        if self.page_idx > 0:
            self.show_page(self.page_idx - 1)

    def go_next(self, _btn):
        if self.page_idx == 2 and not self.selected_disk and not DRY_RUN:
            return
        if self.page_idx == 3:
            self.full_name = self.name_entry.get_text().strip() or "ArcOS User"
            self.username = slugify_user(self.user_entry.get_text().strip() or self.full_name)
            self.hostname = self.host_entry.get_text().strip() or "arcos-sonora"
            p1, p2 = self.pass_entry.get_text(), self.pass2_entry.get_text()
            if len(p1) < 4:
                self.account_err.set_text("Please choose a password of at least 4 characters.")
                return
            if p1 != p2:
                self.account_err.set_text("Passwords do not match.")
                return
            self.password = p1
            self.account_err.set_text("")
        if self.page_idx == 4:
            self.show_page(5)
            threading.Thread(target=self.run_install, daemon=True).start()
            return
        self.show_page(self.page_idx + 1)

    def set_progress(self, frac, msg):
        GLib.idle_add(lambda: (self.progress.set_fraction(frac), self.install_status.set_text(msg), False)[2])

    def run_install(self):
        import time
        steps = [
            (0.15, "Preparing disk partitions..."),
            (0.35, "Formatting filesystem..."),
            (0.60, "Copying ArcOS Sonora files..."),
            (0.80, "Configuring account, language & time zone..."),
            (0.95, "Installing bootloader..."),
            (1.00, "Finishing up..."),
        ]
        if DRY_RUN or not self.selected_disk:
            for frac, msg in steps:
                self.set_progress(frac, f"[Preview] {msg}")
                time.sleep(0.55)
            GLib.idle_add(lambda: (self.show_page(6), False)[1])
            return

        # Real installation path (root required)
        disk = self.selected_disk["path"]
        p_efi = f"{disk}p1" if "nvme" in disk or "mmcblk" in disk else f"{disk}1"
        p_root = f"{disk}p2" if "nvme" in disk or "mmcblk" in disk else f"{disk}2"
        cmds = [
            (0.15, "Preparing disk partitions...", f"parted -s {disk} mklabel gpt mkpart ESP fat32 1MiB 513MiB set 1 esp on mkpart primary ext4 513MiB 100%"),
            (0.35, "Formatting filesystem...", f"mkfs.fat -F32 {p_efi} && mkfs.ext4 -F {p_root}"),
            (0.55, "Copying ArcOS Sonora files...", f"mkdir -p /mnt && mount {p_root} /mnt && mkdir -p /mnt/boot/efi && mount {p_efi} /mnt/boot/efi && cp -ax / /mnt 2>/dev/null || true"),
            (0.80, "Configuring account, language & time zone...", f"echo {self.hostname} > /mnt/etc/hostname && ln -sf /usr/share/zoneinfo/{self.timezone} /mnt/etc/localtime && arch-chroot /mnt useradd -m -G wheel -c '{self.full_name}' {self.username} && echo '{self.username}:{self.password}' | arch-chroot /mnt chpasswd"),
            (0.95, "Installing bootloader...", f"arch-chroot /mnt grub-install --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id=ArcOS 2>/dev/null || true && arch-chroot /mnt grub-mkconfig -o /boot/grub/grub.cfg 2>/dev/null || true"),
        ]
        for frac, msg, cmd in cmds:
            self.set_progress(frac, msg)
            rc = subprocess.call(["pkexec", "sh", "-c", cmd])
            if rc != 0:
                self.set_progress(frac, f"Step failed (exit {rc}). Check installer logs.")
                return
        self.set_progress(1.0, "Done!")
        GLib.idle_add(lambda: (self.show_page(6), False)[1])


class InstallerApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.arcos.installer", flags=Gio.ApplicationFlags.FLAGS_NONE)

    def do_activate(self):
        win = self.get_active_window() or InstallerWindow(self)
        win.present()


if __name__ == "__main__":
    InstallerApp().run()
