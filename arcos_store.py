#!/usr/bin/env python3
"""ArcOS Store: a small GTK4/libadwaita frontend for official Arch and Flathub apps."""
import os
import subprocess
import sys
import threading

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Adw, Gio, GLib, Gtk

APPS = [
    ("Resources", "Live CPU, memory, GPU, network, storage and battery monitor.", "System", "resources", "org.gnome.Resources"),
    ("LibreOffice", "Full office suite for documents, spreadsheets and presentations.", "Productivity", "libreoffice-fresh", "org.libreoffice.LibreOffice"),
    ("Thunderbird", "Email, calendars and contacts.", "Productivity", "thunderbird", "org.mozilla.Thunderbird"),
    ("KeePassXC", "Local password manager with encrypted vaults.", "Security", "keepassxc", "org.keepassxc.KeePassXC"),
    ("GIMP", "Image editing and raster graphics.", "Creative", "gimp", "org.gimp.GIMP"),
    ("Kdenlive", "Multitrack video editing.", "Creative", "kdenlive", "org.kde.kdenlive"),
    ("OBS Studio", "Screen recording and live streaming.", "Creative", "obs-studio", "com.obsproject.Studio"),
    ("Flameshot", "Screenshots with annotation tools.", "Utilities", "flameshot", "org.flameshot.Flameshot"),
    ("VLC", "Media player for a wide range of formats.", "Media", "vlc", "org.videolan.VLC"),
    ("KDE Connect", "Connect your phone and desktop.", "Utilities", "kdeconnect", "org.kde.kdeconnect"),
    ("qBittorrent", "BitTorrent client.", "Internet", "qbittorrent", "org.qbittorrent.qBittorrent"),
    ("Evince", "PDF and document viewer.", "Productivity", "evince", "org.gnome.Evince"),
    ("FileZilla", "FTP, FTPS and SFTP client.", "Internet", "filezilla", "org.filezillaproject.Filezilla"),
    ("7-Zip", "File archive manager and compression tools.", "Utilities", "7zip", None),
    ("File Roller", "Create and extract common archive formats.", "Utilities", "file-roller", "org.gnome.FileRoller"),
    ("GNOME Disks", "Inspect drives, partitions and disk images.", "System", "gnome-disk-utility", "org.gnome.DiskUtility"),
    ("Printer Settings", "Configure printers and print queues.", "System", "system-config-printer", None),
]


def command_output(args, timeout=12):
    try:
        p = subprocess.run(args, capture_output=True, text=True, timeout=timeout)
        return p.returncode, (p.stdout or "") + (p.stderr or "")
    except (OSError, subprocess.SubprocessError) as exc:
        return 1, str(exc)


class StoreApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.arcos.store", flags=Gio.ApplicationFlags.DEFAULT_FLAGS)
        self.window = None
        self.start_page = "updates" if "--updates" in sys.argv else ("diagnostics" if "--diagnostics" in sys.argv else "explore")

    def do_activate(self):
        if self.window is None:
            self.window = Adw.ApplicationWindow(application=self)
            self.window.set_title("ArcOS Store")
            self.window.set_default_size(980, 720)
            self.build_window()
        self.window.present()
        self.show_page(self.start_page)

    def build_window(self):
        header = Adw.HeaderBar()
        header.set_title_widget(Gtk.Label(label="ArcOS Store"))
        self.window.set_titlebar(header)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
        self.window.set_content(root)
        nav = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        nav.set_margin_top(10); nav.set_margin_bottom(10)
        nav.set_margin_start(16); nav.set_margin_end(16)
        self.nav_buttons = {}
        for key, title in (("explore", "Explore"), ("installed", "Installed"), ("updates", "Updates"), ("diagnostics", "Diagnostics")):
            b = Gtk.ToggleButton(label=title)
            b.connect("clicked", lambda _b, k=key: self.show_page(k))
            nav.append(b)
            self.nav_buttons[key] = b
        root.append(nav)

        self.stack = Gtk.Stack()
        self.stack.set_transition_type(Gtk.StackTransitionType.CROSSFADE)
        self.stack.set_vexpand(True)
        root.append(self.stack)
        self.build_explore()
        self.build_installed()
        self.build_updates()
        self.build_diagnostics()

    def show_page(self, name):
        if name not in ("explore", "installed", "updates", "diagnostics"):
            name = "explore"
        self.stack.set_visible_child_name(name)
        for key, button in self.nav_buttons.items():
            button.set_active(key == name)
        if name == "explore":
            self.refresh_apps()
        elif name == "installed":
            self.refresh_installed()
        elif name == "updates":
            self.load_update_history()
        elif name == "diagnostics":
            self.run_diagnostics()

    def build_explore(self):
        page = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        page.set_margin_start(18); page.set_margin_end(18); page.set_margin_bottom(16)
        self.search = Gtk.SearchEntry()
        self.search.set_placeholder_text("Search ArcOS applications…")
        self.search.connect("search-changed", lambda *_: self.refresh_apps())
        page.append(self.search)
        note = Gtk.Label(label="Install from official Arch repositories or Flathub. A system authorization prompt appears before changes.")
        note.set_wrap(True); note.set_xalign(0); note.add_css_class("dim-label")
        page.append(note)
        scroll = Gtk.ScrolledWindow(); scroll.set_vexpand(True)
        self.app_list = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        scroll.set_child(self.app_list)
        page.append(scroll)
        self.stack.add_named(page, "explore")

    def refresh_apps(self):
        if not hasattr(self, "app_list"):
            return
        child = self.app_list.get_first_child()
        while child:
            nxt = child.get_next_sibling(); self.app_list.remove(child); child = nxt
        query = self.search.get_text().strip().lower()
        for name, description, category, package, flatpak_id in APPS:
            if query and query not in " ".join((name, description, category, package, flatpak_id or "")).lower():
                continue
            frame = Gtk.Frame()
            frame.add_css_class("card")
            row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
            row.set_margin_top(10); row.set_margin_bottom(10); row.set_margin_start(12); row.set_margin_end(12)
            text = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=3)
            title = Gtk.Label(label=name, xalign=0); title.add_css_class("heading")
            sub = Gtk.Label(label=f"{category} · {description}", xalign=0); sub.set_wrap(True); sub.add_css_class("dim-label")
            text.append(title); text.append(sub); text.set_hexpand(True)
            row.append(text)
            installed_arch = command_output(["pacman", "-Q", package])[0] == 0
            arch_btn = Gtk.Button(label="Installed (Arch)" if installed_arch else "Install · Arch")
            arch_btn.set_sensitive(not installed_arch)
            arch_btn.connect("clicked", lambda _b, p=package, n=name, btn=arch_btn: self.confirm_action(n, "install", p, btn))
            row.append(arch_btn)
            if flatpak_id:
                installed_flatpak = command_output(["flatpak", "info", "--system", flatpak_id])[0] == 0
                flat_btn = Gtk.Button(label="Installed (Flatpak)" if installed_flatpak else "Install · Flathub")
                flat_btn.set_sensitive(not installed_flatpak)
                flat_btn.connect("clicked", lambda _b, app=flatpak_id, n=name, btn=flat_btn: self.confirm_action(n, "flatpak-install", app, btn))
                row.append(flat_btn)
            frame.set_child(row)
            self.app_list.append(frame)

    def build_installed(self):
        page = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        page.set_margin_start(18); page.set_margin_end(18); page.set_margin_bottom(16)
        heading = Gtk.Label(label="Installed applications", xalign=0); heading.add_css_class("title-1")
        page.append(heading)
        self.installed_list = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        scroll = Gtk.ScrolledWindow(); scroll.set_vexpand(True); scroll.set_child(self.installed_list)
        page.append(scroll)
        self.stack.add_named(page, "installed")

    def refresh_installed(self):
        if not hasattr(self, "installed_list"):
            return
        child = self.installed_list.get_first_child()
        while child:
            nxt = child.get_next_sibling(); self.installed_list.remove(child); child = nxt
        count = 0
        for name, description, category, package, flatpak_id in APPS:
            sources = []
            if command_output(["pacman", "-Q", package])[0] == 0:
                sources.append("Arch package")
            if flatpak_id and command_output(["flatpak", "info", "--system", flatpak_id])[0] == 0:
                sources.append("Flathub")
            if sources:
                row = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
                row.set_margin_top(8); row.set_margin_bottom(8); row.set_margin_start(12); row.set_margin_end(12)
                title = Gtk.Label(label=name, xalign=0); title.add_css_class("heading")
                sub = Gtk.Label(label=" · ".join(sources), xalign=0); sub.add_css_class("dim-label")
                row.append(title); row.append(sub)
                frame = Gtk.Frame(); frame.add_css_class("card"); frame.set_child(row)
                self.installed_list.append(frame)
                count += 1
        if count == 0:
            empty = Gtk.Label(label="No applications from the ArcOS catalogue are installed yet.")
            empty.add_css_class("dim-label")
            self.installed_list.append(empty)

    def confirm_action(self, name, action, target, button):
        source = "Flathub" if action == "flatpak-install" else "official Arch repositories"
        dialog = Adw.MessageDialog(transient_for=self.window, heading=f"Install {name}?",
                                   body=f"ArcOS will install this application from {source}. You will be asked to authorize the system change.")
        dialog.add_response("cancel", "Cancel")
        dialog.add_response("install", "Install")
        dialog.set_response_appearance("install", Adw.ResponseAppearance.SUGGESTED)
        dialog.connect("response", lambda _d, response: self.run_helper([action, target], button, name) if response == "install" else None)
        dialog.present()

    def run_helper(self, args, button, label):
        button.set_sensitive(False)
        button.set_label("Working…")
        def worker():
            try:
                p = subprocess.Popen(["pkexec", "/usr/local/bin/arcos-pkg-helper"] + args,
                                     stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
                output, _ = p.communicate()
                rc = p.returncode
            except OSError as exc:
                output, rc = str(exc), 1
            GLib.idle_add(self.finish_helper, button, label, rc, output)
        threading.Thread(target=worker, daemon=True).start()

    def finish_helper(self, button, label, rc, output):
        if rc == 0:
            button.set_label("Installed")
            button.set_sensitive(False)
        else:
            button.set_label("Try again")
            button.set_sensitive(True)
        dialog = Adw.MessageDialog(transient_for=self.window,
                                   heading=(f"{label} installed" if rc == 0 else f"Could not install {label}"),
                                   body=(output[-1800:] if output.strip() else ("Operation completed." if rc == 0 else "The operation was cancelled or failed.")))
        dialog.add_response("ok", "Close")
        dialog.set_default_response("ok")
        dialog.present()
        return GLib.SOURCE_REMOVE

    def build_updates(self):
        page = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        page.set_margin_start(18); page.set_margin_end(18); page.set_margin_top(16); page.set_margin_bottom(16)
        heading = Gtk.Label(label="System updates", xalign=0); heading.add_css_class("title-1")
        page.append(heading)
        note = Gtk.Label(label="ArcOS uses full system upgrades (pacman -Syu), never partial upgrades. Review Arch Linux news before major updates; some releases require manual intervention.", xalign=0)
        note.set_wrap(True); note.add_css_class("dim-label")
        page.append(note)
        actions = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        check = Gtk.Button(label="Check for updates")
        check.connect("clicked", lambda *_: self.check_updates())
        update = Gtk.Button(label="Install system updates")
        update.add_css_class("suggested-action")
        update.connect("clicked", lambda *_: self.confirm_update())
        news = Gtk.Button(label="Read Arch News")
        news.connect("clicked", lambda *_: Gio.AppInfo.launch_default_for_uri("https://archlinux.org/news/", None))
        actions.append(check); actions.append(update); actions.append(news)
        page.append(actions)
        self.update_status = Gtk.Label(label="Check for available updates before installing them.", xalign=0)
        self.update_status.set_wrap(True)
        page.append(self.update_status)
        self.update_log = Gtk.TextView(); self.update_log.set_editable(False); self.update_log.add_css_class("monospace"); self.update_log.set_wrap_mode(Gtk.WrapMode.WORD_CHAR)
        scroll = Gtk.ScrolledWindow(); scroll.set_vexpand(True); scroll.set_child(self.update_log)
        page.append(scroll)
        self.stack.add_named(page, "updates")

    def check_updates(self):
        self.update_status.set_text("Checking official repositories…")
        def worker():
            rc, out = command_output(["checkupdates"], 120)
            GLib.idle_add(self.show_update_check, rc, out)
        threading.Thread(target=worker, daemon=True).start()

    def show_update_check(self, rc, out):
        if rc in (0, 2):
            lines = [x for x in out.splitlines() if x.strip()]
            self.update_status.set_text(f"{len(lines)} package update(s) available." if lines else "ArcOS is up to date.")
            self.update_log.get_buffer().set_text("\n".join(lines) if lines else "No package updates are currently available.")
        else:
            self.update_status.set_text("Could not check for updates. Check your network connection and package database.")
            self.update_log.get_buffer().set_text(out)
        return GLib.SOURCE_REMOVE

    def confirm_update(self):
        dialog = Adw.MessageDialog(transient_for=self.window, heading="Install system updates?",
            body="This performs a full pacman -Syu upgrade and then updates system-wide Flatpak applications. If a Snapper root configuration exists, ArcOS creates pre/post snapshots. Save your work first.")
        dialog.add_response("cancel", "Cancel")
        dialog.add_response("update", "Install updates")
        dialog.set_response_appearance("update", Adw.ResponseAppearance.SUGGESTED)
        dialog.connect("response", lambda _d, r: self.run_update() if r == "update" else None)
        dialog.present()

    def run_update(self):
        self.update_status.set_text("Updating the system. Keep ArcOS running…")
        self.update_log.get_buffer().set_text("Starting privileged full system upgrade…\n")
        def worker():
            try:
                p = subprocess.Popen(["pkexec", "/usr/local/bin/arcos-pkg-helper", "update"],
                                     stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
                out, _ = p.communicate(); rc = p.returncode
            except OSError as exc:
                out, rc = str(exc), 1
            GLib.idle_add(self.finish_update, rc, out)
        threading.Thread(target=worker, daemon=True).start()

    def finish_update(self, rc, out):
        self.update_status.set_text("Update completed. Restart is recommended after kernel or core system updates." if rc == 0 else "Update failed or was cancelled. Review the log and Arch News.")
        self.update_log.get_buffer().set_text(out[-30000:])
        return GLib.SOURCE_REMOVE

    def load_update_history(self):
        if not hasattr(self, "update_log"):
            return
        rc, out = command_output(["tail", "-n", "35", "/var/log/pacman.log"])
        if rc == 0:
            self.update_log.get_buffer().set_text(out)

    def build_diagnostics(self):
        page = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        page.set_margin_start(18); page.set_margin_end(18); page.set_margin_top(16); page.set_margin_bottom(16)
        heading = Gtk.Label(label="ArcOS diagnostics", xalign=0); heading.add_css_class("title-1")
        page.append(heading)
        note = Gtk.Label(label="Collects local system, Hyprland, plugin and ArcOS shell status. Review the output before sharing it; it can contain device and system details.", xalign=0)
        note.set_wrap(True); note.add_css_class("dim-label"); page.append(note)
        run = Gtk.Button(label="Run diagnostics")
        run.connect("clicked", lambda *_: self.run_diagnostics())
        page.append(run)
        self.diag_view = Gtk.TextView(); self.diag_view.set_editable(False); self.diag_view.add_css_class("monospace"); self.diag_view.set_wrap_mode(Gtk.WrapMode.WORD_CHAR)
        scroll = Gtk.ScrolledWindow(); scroll.set_vexpand(True); scroll.set_child(self.diag_view)
        page.append(scroll)
        self.stack.add_named(page, "diagnostics")

    def run_diagnostics(self):
        if not hasattr(self, "diag_view"):
            return
        self.diag_view.get_buffer().set_text("Collecting diagnostics…")
        def worker():
            rc, out = command_output(["arcos-diagnose"], 30)
            GLib.idle_add(lambda: (self.diag_view.get_buffer().set_text(out or "No diagnostic output."), GLib.SOURCE_REMOVE)[1])
        threading.Thread(target=worker, daemon=True).start()


if __name__ == "__main__":
    raise SystemExit(StoreApp().run([sys.argv[0]]))
