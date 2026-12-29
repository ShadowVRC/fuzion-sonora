#!/usr/bin/env python3
"""ArcOS Sonora graphical installer.

   arcos-installer             launch the graphical installer
   arcos-installer --dry-run   preview the full flow without touching any disk

   A real installation erases the selected disk and downloads Arch packages, so it
   requires an unmounted target disk and a working network connection.
"""
import json
import os
import re
import shlex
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
            ["lsblk", "-J", "-o", "NAME,SIZE,MODEL,TRAN,TYPE,RM,MOUNTPOINTS"],
            text=True, timeout=5,
        )
        data = json.loads(out)
    except (OSError, subprocess.SubprocessError, json.JSONDecodeError) as exc:
        raise RuntimeError(f"Unable to inspect disks with lsblk: {exc}") from exc

    def is_mounted(device):
        if any(device.get("mountpoints") or []):
            return True
        return any(is_mounted(child) for child in device.get("children") or [])

    disks = []
    for dev in data.get("blockdevices", []):
        if dev.get("type") != "disk":
            continue
        name = dev.get("name", "")
        if not name or name.startswith(("loop", "sr", "ram", "zram")):
            continue
        # Never offer the live boot drive or another mounted disk for erasure.
        if is_mounted(dev):
            continue
        disks.append({
            "path": f"/dev/{name}",
            "size": dev.get("size", "?"),
            "model": (dev.get("model") or "Disk").strip(),
            "tran": (dev.get("tran") or "").upper(),
            "removable": bool(dev.get("rm")),
        })
    return disks


def slugify_user(full_name):
    s = re.sub(r"[^a-z0-9_-]", "", full_name.lower().replace(" ", ""))
    s = re.sub(r"^[^a-z_]+", "", s)
    return s[:24] or "user"


def build_install_script(disk, username, full_name, hostname, timezone, locale,
                         mode="erase", start=0, size=0):
    """Build the privileged installation script; values are quoted as shell literals."""
    q = shlex.quote
    return f"""set -Eeuo pipefail
IFS= read -r INSTALL_PASSWORD
DISK={q(disk)}
USER_NAME={q(username)}
FULL_NAME={q(full_name)}
HOST_NAME={q(hostname)}
TIME_ZONE={q(timezone)}
LOCALE={q(locale)}
MODE={q(mode)}
START={int(start)}
SIZE={int(size)}

progress() {{ printf 'ARCOS_PROGRESS:%s\\n' "$1"; }}
case "$DISK" in *nvme*|*mmcblk*) P2="${{DISK}}p2"; P3="${{DISK}}p3" ;; *) P2="${{DISK}}2"; P3="${{DISK}}3" ;; esac
[ -b "$DISK" ] || {{ echo "Selected disk is no longer available: $DISK" >&2; exit 1; }}
if lsblk -nrpo MOUNTPOINT "$DISK" | grep -v '^[[:space:]]*$' >/dev/null; then
    echo "Selected disk has a mounted partition; unmount it and try again." >&2
    exit 1
fi
release_mnt() {{
    sync
    # stop background helpers (such as the package key agent) still running from the new system
    for proc in /proc/[0-9]*; do
        if readlink "$proc/root" "$proc/cwd" "$proc/exe" "$proc"/fd/* 2>/dev/null | grep -qE '^/mnt(/|$)'; then
            kill "${{proc#/proc/}}" 2>/dev/null || true
        fi
    done
    sleep 1
    # if something still holds it, detach now and let it finish closing; data is already synced
    umount -R /mnt 2>/dev/null || umount -R -l /mnt
    sync
}}
cleanup() {{
    result=$?
    if [ "$result" -ne 0 ] && mountpoint -q /mnt; then
    gpgconf --homedir /mnt/etc/pacman.d/gnupg --kill all 2>/dev/null || true
        release_mnt || echo "WARNING: could not unmount /mnt after the failure." >&2
    fi
    return "$result"
}}
trap cleanup EXIT

# The live system's pacman.conf has no [multilib], so the 32-bit packages needed by
# Steam and Wine could not be found. Use a copy with it switched on.
PACMAN_CONF=$(mktemp)
cp /etc/pacman.conf "$PACMAN_CONF"
if ! grep -q '^\\[multilib\\]' "$PACMAN_CONF"; then
    printf '\\n[multilib]\\nInclude = /etc/pacman.d/mirrorlist\\n' >> "$PACMAN_CONF"
fi

progress 'Creating disk layout...'
echo "ARCOS_PROGRESS:Checking the internet connection..."
CHECK_DB=$(mktemp -d)
chmod 755 "$CHECK_DB"   # pacman downloads as its own user
if ! pacman --config "$PACMAN_CONF" --dbpath "$CHECK_DB" -Sy --noconfirm; then
    rm -rf "$CHECK_DB"
    echo "ERROR: Cannot download packages. Connect to Wi-Fi or a cable and try again. Your disk has not been changed."
    exit 1
fi
rm -rf "$CHECK_DB"
# clear anything a previous, failed attempt left mounted
gpgconf --homedir /mnt/etc/pacman.d/gnupg --kill all 2>/dev/null || true
umount -R /mnt 2>/dev/null || true
if [ "$MODE" = erase ]; then
    wipefs -a "$DISK"
    parted -s "$DISK" mklabel gpt
    parted -s "$DISK" mkpart BIOSGRUB 1MiB 3MiB
    parted -s "$DISK" set 1 bios_grub on
    parted -s "$DISK" mkpart ESP fat32 3MiB 1027MiB
    parted -s "$DISK" set 2 esp on
    parted -s "$DISK" mkpart primary ext4 1027MiB 100%
    udevadm settle
    ESP_DEV="$P2"; ROOT_DEV="$P3"
else
    [ -d /sys/firmware/efi ] || {{ echo "ERROR: Keeping another system needs the USB to be started in UEFI mode. Nothing was changed."; exit 1; }}
    NEW_PARTS=$(mktemp)
    python3 /usr/local/lib/arcos/arcos_disk.py prepare --disk "$DISK" --mode "$MODE" --start "$START" --size "$SIZE" --out "$NEW_PARTS"
    {{ IFS= read -r ESP_DEV; IFS= read -r ROOT_DEV; }} < "$NEW_PARTS"
fi
mkfs.fat -F32 "$ESP_DEV"
mkfs.ext4 -F "$ROOT_DEV"
mount "$ROOT_DEV" /mnt
mkdir -p /mnt/boot/efi
mount "$ESP_DEV" /mnt/boot/efi

progress 'Installing Arch Linux and desktop packages...'
mapfile -t EXTRA_PACKAGES < <(grep -Ev '^[[:space:]]*(#|$)' /usr/share/arcos/installer-packages.txt)
pacstrap -C "$PACMAN_CONF" -K /mnt base linux linux-firmware grub efibootmgr sudo networkmanager sddm amd-ucode intel-ucode "${{EXTRA_PACKAGES[@]}}"
cp "$PACMAN_CONF" /mnt/etc/pacman.conf
chmod 644 /mnt/etc/pacman.conf
genfstab -U /mnt >> /mnt/etc/fstab

progress 'Installing ArcOS desktop files...'
mkdir -p /mnt/usr/local/bin /mnt/usr/local/lib/arcos /mnt/usr/share
cp -a /usr/local/bin/arcos-* /usr/local/bin/fuzion-run /usr/local/bin/systemsettings /usr/local/bin/kcmshell6 /mnt/usr/local/bin/
rm -f /mnt/usr/local/bin/arcos-installer /mnt/usr/local/bin/arcos-liveuser-setup
cp -a /usr/local/lib/arcos/. /mnt/usr/local/lib/arcos/
for path in \\
    /usr/share/arcos /usr/share/fuzion /usr/share/backgrounds/arcos-sonora \\
    /usr/share/color-schemes/ArcOSDark.colors /usr/share/color-schemes/ArcOSLight.colors \\
    /usr/share/icons/ArcOS-Sonora /usr/share/plymouth/themes/fuzion \\
    /usr/share/plasma/plasmoids/org.arcos.* \\
    /usr/share/plasma/look-and-feel/org.arcos.desktop \\
    /usr/share/sddm/themes/arcos-sonora \\
    /usr/share/applications/org.arcos.settings.desktop \\
    /usr/share/applications/fuzion-windows-app.desktop \\
    /usr/local/share/applications; do
    if [ -e "$path" ]; then
        mkdir -p "/mnt$(dirname "$path")"
        cp -a "$path" "/mnt$(dirname "$path")/"
    fi
done
cp -a /etc/os-release /mnt/etc/os-release
mkdir -p /mnt/etc/sddm.conf.d /mnt/etc/xdg
cp -a /etc/sddm.conf.d/20-arcos-theme.conf /mnt/etc/sddm.conf.d/
cp -a /etc/xdg/mimeapps.list /mnt/etc/xdg/
mkdir -p /mnt/etc/pacman.d/hooks
cp -a /etc/pacman.d/hooks/zz-arcos-clean.hook /mnt/etc/pacman.d/hooks/
mkdir -p /mnt/etc/skel
cp -a /etc/skel/. /mnt/etc/skel/

progress 'Configuring account, language, and boot...'
arch-chroot /mnt /usr/bin/env USER_NAME="$USER_NAME" FULL_NAME="$FULL_NAME" HOST_NAME="$HOST_NAME" \\
    TIME_ZONE="$TIME_ZONE" LOCALE="$LOCALE" DISK="$DISK" MODE="$MODE" /bin/bash -e <<'CHROOT'
echo "$HOST_NAME" > /etc/hostname
ln -sf "/usr/share/zoneinfo/$TIME_ZONE" /etc/localtime
echo 'KEYMAP=us' > /etc/vconsole.conf
sed -i "s/^#$LOCALE UTF-8/$LOCALE UTF-8/" /etc/locale.gen
printf 'LANG=%s\\n' "$LOCALE" > /etc/locale.conf
locale-gen
useradd -m -G wheel -c "$FULL_NAME" "$USER_NAME"
printf '%%wheel ALL=(ALL:ALL) ALL\\n' > /etc/sudoers.d/10-wheel
chmod 0440 /etc/sudoers.d/10-wheel
systemctl enable NetworkManager.service sddm.service bluetooth.service power-profiles-daemon.service
mkdir -p /etc/plymouth
printf '[Daemon]\\nTheme=fuzion\\nShowDelay=0\\n' > /etc/plymouth/plymouthd.conf
python3 - <<'PY'
import re
path = "/etc/mkinitcpio.conf"
text = open(path, encoding="utf-8").read()
match = re.search(r"(?m)^(\\s*HOOKS=\\()(.*?)(\\)\\s*(?:#.*)?)$", text)
if not match:
    raise SystemExit("No HOOKS array found in /etc/mkinitcpio.conf")
hooks = match.group(2).split()
if "plymouth" not in hooks:
    anchor = "kms" if "kms" in hooks else "udev"
    if anchor not in hooks:
        raise SystemExit("No kms/udev hook found in /etc/mkinitcpio.conf")
    hooks.insert(hooks.index(anchor) + 1, "plymouth")
    text = text[:match.start()] + match.group(1) + " ".join(hooks) + match.group(3) + text[match.end():]
    open(path, "w", encoding="utf-8").write(text)
PY
mkinitcpio -P
/usr/local/bin/arcos-clean-defaults
GPUS=$(lspci 2>/dev/null | grep -iE 'vga|3d|display' || true)
if echo "$GPUS" | grep -qi nvidia && echo "$GPUS" | grep -qiE 'intel|advanced micro'; then
    sed -i 's/^GRUB_CMDLINE_LINUX_DEFAULT="/&modprobe.blacklist=nouveau /' /etc/default/grub
fi
sed -i 's/^GRUB_CMDLINE_LINUX_DEFAULT="/&quiet splash /' /etc/default/grub
if [ "$MODE" != erase ]; then
    # own boot partition plus a firmware entry; the other system's boot files are not touched
    grub-install --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id=ArcOS
fi
# Start straight into ArcOS, with no boot menu. Other systems are chosen from the computer's own
# boot menu. (Listing them in GRUB would make it show its menu again.)
sed -i 's/^GRUB_TIMEOUT=.*/GRUB_TIMEOUT=0/; s/^GRUB_TIMEOUT_STYLE=.*/GRUB_TIMEOUT_STYLE=hidden/' /etc/default/grub
echo 'GRUB_DISABLE_OS_PROBER=true' >> /etc/default/grub
if [ -d /sys/firmware/efi ]; then
    grub-install --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id=ArcOS --removable
else
    grub-install --target=i386-pc "$DISK"
fi
grub-mkconfig -o /boot/grub/grub.cfg
CHROOT

printf '%s:%s\\n' "$USER_NAME" "$INSTALL_PASSWORD" | arch-chroot /mnt chpasswd
unset INSTALL_PASSWORD
release_mnt || echo "Note: the new drive is still in use; shutting down will close it safely."
progress 'Installation complete.'
"""


def scan_disk(path):
    """Partitions and free space of one disk (needs administrator rights)."""
    helper = os.path.join(os.path.dirname(os.path.abspath(__file__)), "arcos_disk.py")
    p = subprocess.run(["sudo", "-n", "python3", helper, "scan", path], capture_output=True, text=True, timeout=180)
    if p.returncode:
        raise RuntimeError((p.stdout + p.stderr).strip()[-200:] or "Could not read the disk.")
    return json.loads(p.stdout)


GB = 1024 ** 3
MIN_GB = 31


class DiskPicker(Gtk.Box):
    """Disk list, partition map and the choice of what to do. Nothing is chosen in advance."""

    def __init__(self):
        super().__init__(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        self.disks, self.segments, self.segment, self.mode = [], [], None, None
        self.generation = 0
        self.disk = None

        grp = Adw.PreferencesGroup()
        self.combo = Adw.ComboRow(title="Disk")
        self.combo.connect("notify::selected", lambda *_: self.load_disk())
        refresh = Gtk.Button(label="Refresh")
        refresh.set_valign(Gtk.Align.CENTER)
        refresh.connect("clicked", lambda _b: self.refresh())
        self.combo.add_suffix(refresh)
        grp.add(self.combo)
        self.append(grp)

        self.map = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=4)
        scroller = Gtk.ScrolledWindow()
        scroller.set_policy(Gtk.PolicyType.AUTOMATIC, Gtk.PolicyType.NEVER)
        scroller.set_child(self.map)
        scroller.set_min_content_height(72)
        self.append(scroller)

        self.info = Gtk.Label(xalign=0, wrap=True)
        self.info.add_css_class("arcos-sub")
        self.append(self.info)

        choices = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        self.radios = {}
        first = Gtk.CheckButton()  # hidden member of the group, so no visible choice starts selected
        self.none_radio = first
        for mode, text in (("free", "Install into the selected free space"),
                           ("shrink", "Shrink the selected partition and install next to it"),
                           ("replace", "Replace the selected partition (erases it)"),
                           ("erase", "Erase the whole disk")):
            r = Gtk.CheckButton(label=text)
            r.set_group(first)
            r.connect("toggled", lambda b, m=mode: self.set_mode(m) if b.get_active() else None)
            choices.append(r)
            self.radios[mode] = r
        self.append(choices)

        self.size_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        self.size_box.append(Gtk.Label(label="ArcOS size (GB)"))
        self.adjust = Gtk.Adjustment(lower=MIN_GB, upper=MIN_GB, step_increment=1, page_increment=10)
        slider = Gtk.Scale(orientation=Gtk.Orientation.HORIZONTAL, adjustment=self.adjust, draw_value=False)
        slider.set_hexpand(True)
        self.size_box.append(slider)
        self.size_box.append(Gtk.SpinButton(adjustment=self.adjust, digits=0))
        self.adjust.connect("value-changed", lambda *_: self.update_result())
        self.append(self.size_box)

        self.result = Gtk.Label(xalign=0, wrap=True)
        self.append(self.result)
        self.refresh()

    # ---- data
    def refresh(self):
        keep = self.disk["path"] if self.disk else None
        try:
            self.disks = list_disks()
            error = ""
        except RuntimeError as exc:
            self.disks, error = [], str(exc)
        names = ["%s  (%s, %s)" % (d["model"], d["path"], d["size"]) for d in self.disks]
        self.disk = None
        self.combo.set_model(Gtk.StringList.new(names))
        paths = [d["path"] for d in self.disks]
        if paths:
            self.combo.set_selected(paths.index(keep) if keep in paths else 0)
        self.load_disk()
        if not paths:
            self.info.set_text(error or "No disk found. Attach one and press Refresh.")

    def load_disk(self):
        i = self.combo.get_selected()
        self.disk = self.disks[i] if 0 <= i < len(self.disks) else None
        self.segments, self.segment = [], None
        self.generation += 1
        self.draw_map()
        self.select(None)
        if not self.disk:
            return
        self.info.set_text("Reading partitions\u2026")
        path, ticket = self.disk["path"], self.generation

        def work():
            try:
                data, error = scan_disk(path), ""
            except (OSError, RuntimeError, ValueError, subprocess.SubprocessError) as exc:
                data, error = {"segments": []}, str(exc)
            GLib.idle_add(lambda: (self.loaded(ticket, data, error), False)[1])
        threading.Thread(target=work, daemon=True).start()

    def loaded(self, ticket, data, error):
        if ticket != self.generation:
            return  # an older scan finished late
        self.segments = data["segments"]
        self.draw_map()
        self.select(None)
        if error:
            self.info.set_text(error)
        elif data.get("table") != "gpt":
            self.info.set_text("This disk has no GPT partition table, so it can only be erased.")
        else:
            self.info.set_text("Click a partition or free space above.")

    def draw_map(self):
        child = self.map.get_first_child()
        while child:
            self.map.remove(child)
            child = self.map.get_first_child()
        total = sum(s["bytes"] for s in self.segments) or 1
        group = None
        for seg in self.segments:
            name = "Free space" if seg["kind"] == "free" else (seg["label"] or seg["path"])
            label = Gtk.Label(label="%s\n%.1f GB %s" % (name[:22], seg["bytes"] / GB, seg["fs"].upper()))
            label.set_ellipsize(3)
            button = Gtk.ToggleButton()
            button.set_child(label)
            button.set_size_request(max(84, int(340 * seg["bytes"] / total)), 64)
            if group:
                button.set_group(group)
            group = group or button
            button.connect("toggled", lambda b, s=seg: self.select(s) if b.get_active() else None)
            self.map.append(button)

    # ---- choices
    def select(self, seg):
        self.segment, self.mode = seg, None
        self.none_radio.set_active(True)
        allowed = {"erase": self.disk is not None, "free": False, "shrink": False, "replace": False}
        if seg and seg["kind"] == "free":
            allowed["free"] = seg["bytes"] >= MIN_GB * GB
        elif seg:
            allowed["shrink"] = seg["min_bytes"] is not None and seg["bytes"] - seg["min_bytes"] >= MIN_GB * GB
            allowed["replace"] = not seg["protected"] and seg["bytes"] >= MIN_GB * GB
        for mode, radio in self.radios.items():
            radio.set_sensitive(allowed[mode])
        if seg:
            self.info.set_text(seg["why"] or ("Empty space." if seg["kind"] == "free" else
                               "%s, %.1f GB" % (seg["path"], seg["bytes"] / GB)))
        self.size_box.set_visible(False)
        self.result.set_text("")

    def set_mode(self, mode):
        self.mode = mode
        seg = self.segment
        self.size_box.set_visible(mode in ("free", "shrink"))
        if mode in ("free", "shrink"):
            room = seg["bytes"] if mode == "free" else seg["bytes"] - seg["min_bytes"]
            upper = int(room // GB)
            self.adjust.set_upper(upper)
            self.adjust.set_value(upper if mode == "free" else max(MIN_GB, upper // 2))
        self.update_result()

    def size_bytes(self):
        if self.mode not in ("free", "shrink"):
            return 0
        wanted = int(self.adjust.get_value()) * GB
        return min(wanted, self.segment["bytes"]) if self.mode == "free" else wanted

    def update_result(self):
        self.result.set_text(self.describe())

    def describe(self):
        if not self.mode or not self.disk:
            return ""
        if self.mode == "erase":
            return "EVERYTHING on %s (%s) will be erased." % (self.disk["model"], self.disk["path"])
        seg, size = self.segment, self.size_bytes() / GB
        if self.mode == "free":
            return "ArcOS uses %.0f GB of empty space. No partition is changed." % size
        if self.mode == "replace":
            return "%s (%.0f GB) will be ERASED for ArcOS. Other partitions are kept." % (seg["path"], seg["bytes"] / GB)
        return "%s shrinks to about %.0f GB and ArcOS gets %.0f GB. Its files are kept." % (
            seg["label"] or seg["path"], seg["bytes"] / GB - size, size)

    def choice(self):
        """What to install, or None while nothing is chosen."""
        if not self.disk or not self.mode:
            return None
        return {"disk": self.disk, "mode": self.mode, "start": self.segment["start"] if self.segment else 0,
                "size": self.size_bytes(), "text": self.describe()}


class InstallerWindow(Adw.ApplicationWindow):
    def __init__(self, app):
        super().__init__(application=app, title="Install ArcOS Sonora")
        self.set_default_size(760, 640)
        self.set_resizable(False)

        self.locale = "en_US.UTF-8"
        self.timezone = detect_timezone()
        self.install_choice = None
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
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        title = Gtk.Label(label="Choose where to install")
        title.add_css_class("arcos-title")
        title.set_halign(Gtk.Align.START)
        box.append(title)

        sub = Gtk.Label(label="Back up important files before changing partitions.")
        sub.add_css_class("arcos-sub")
        sub.set_halign(Gtk.Align.START)
        box.append(sub)

        self.picker = DiskPicker()
        box.append(self.picker)
        self.disk_err = Gtk.Label(label="")
        self.disk_err.set_halign(Gtk.Align.START)
        box.append(self.disk_err)

        page = Gtk.ScrolledWindow()
        page.set_child(self._wrap_page(box))
        self.stack.add_named(page, "disk")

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
        self.sum_disk = Adw.ActionRow(title="Disk changes")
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

        self.detail = Gtk.Label(label="")
        self.detail.add_css_class("arcos-sub")
        self.detail.set_ellipsize(3)  # Pango.EllipsizeMode.END
        self.detail.set_max_width_chars(60)
        box.append(self.detail)

        self.install_return_btn = Gtk.Button(label="Return to summary")
        self.install_return_btn.set_halign(Gtk.Align.CENTER)
        self.install_return_btn.set_visible(False)
        self.install_return_btn.connect("clicked", lambda _: self.show_page(4))
        box.append(self.install_return_btn)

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
            self.sum_disk.set_subtitle(GLib.markup_escape_text(
                self.install_choice["text"] if self.install_choice else "Preview disk"))
            self.sum_user.set_subtitle(f"{self.full_name} (@{self.username}) · {self.hostname}")

    def go_back(self, _btn):
        if self.page_idx > 0:
            self.show_page(self.page_idx - 1)

    def go_next(self, _btn):
        if self.page_idx == 2:
            self.install_choice = self.picker.choice()
            if not self.install_choice and not DRY_RUN:
                self.disk_err.set_text("Choose a space and what to do with it.")
                return
            self.disk_err.set_text("")
        if self.page_idx == 3:
            self.full_name = self.name_entry.get_text().strip() or "ArcOS User"
            self.username = slugify_user(self.user_entry.get_text().strip() or self.full_name)
            self.hostname = self.host_entry.get_text().strip() or "arcos-sonora"
            if not re.fullmatch(r"[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?", self.hostname):
                self.account_err.set_text("Computer name must contain only letters, numbers, and hyphens.")
                return
            if self.username == "root":
                self.account_err.set_text("Please choose a different username.")
                return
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
            self.confirm_install()
            return
        self.show_page(self.page_idx + 1)

    def start_install(self):
        self.show_page(5)
        self.install_return_btn.set_visible(False)
        threading.Thread(target=self.run_install, daemon=True).start()

    def confirm_install(self):
        if DRY_RUN:
            self.start_install()
            return
        dialog = Adw.MessageDialog(transient_for=self, heading="Change this disk now?",
                                   body=self.install_choice["text"] + " This cannot be undone.")
        dialog.add_response("cancel", "Cancel")
        dialog.add_response("go", "Install")
        dialog.set_response_appearance("go", Adw.ResponseAppearance.DESTRUCTIVE)
        dialog.set_default_response("cancel")
        dialog.connect("response", lambda _d, r: self.start_install() if r == "go" else None)
        dialog.present()

    def set_progress(self, frac, msg):
        GLib.idle_add(lambda: (self.progress.set_fraction(frac), self.install_status.set_text(msg), False)[2])

    def run_install(self):
        import time
        if DRY_RUN:
            steps = [
                (0.15, "Preparing disk partitions..."),
                (0.35, "Formatting filesystem..."),
                (0.60, "Installing Arch Linux and desktop packages..."),
                (0.80, "Configuring account, language & time zone..."),
                (0.95, "Installing bootloader..."),
                (1.00, "Finishing up..."),
            ]
            for frac, msg in steps:
                self.set_progress(frac, f"[Preview] {msg}")
                time.sleep(0.55)
            GLib.idle_add(lambda: (self.show_page(6), False)[1])
            return

        choice = self.install_choice
        if not choice:
            self._installation_failed("No install disk is available.")
            return

        script = build_install_script(
            choice["disk"]["path"], self.username, self.full_name,
            self.hostname, self.timezone, self.locale,
            choice["mode"], choice["start"], choice["size"],
        )
        log_path = os.path.expanduser("~/.cache/arcos/installer.log")
        self.set_progress(0.05, "Requesting administrator permission...")
        try:
            os.makedirs(os.path.dirname(log_path), exist_ok=True)
            sudo_ok = subprocess.run(["sudo", "-n", "true"], capture_output=True).returncode == 0
            elevate = ["sudo", "-n"] if sudo_ok else ["pkexec"]
            process = subprocess.Popen(
                elevate + ["/usr/bin/bash", "-c", script],
                stdin=subprocess.PIPE, stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT, text=True, bufsize=1,
            )
            if process.stdin is None or process.stdout is None:
                raise OSError("Installer process pipes could not be opened.")
            try:
                process.stdin.write(self.password + "\n")
            except BrokenPipeError:
                pass
            process.stdin.close()
            recent_output = []
            with open(log_path, "w", encoding="utf-8") as log:
                for line in process.stdout:
                    log.write(line)
                    log.flush()
                    line = line.rstrip()
                    if line.startswith("ARCOS_PROGRESS:"):
                        message = line.split(":", 1)[1]
                        progress = {
                            "Creating disk layout...": 0.15,
                            "Installing Arch Linux and desktop packages...": 0.45,
                            "Installing ArcOS desktop files...": 0.70,
                            "Configuring account, language, and boot...": 0.90,
                            "Installation complete.": 1.0,
                        }.get(message, 0.05)
                        self.set_progress(progress, message)
                    elif line:
                        GLib.idle_add(lambda t=line[:90]: (self.detail.set_text(t), False)[1])
                        recent_output.append(line)
                        recent_output = recent_output[-4:]
            result = process.wait()
        except OSError as exc:
            self._installation_failed(f"Could not start the installer: {exc}")
            return

        if result:
            details = " ".join(recent_output)
            message = f"Installation failed (exit {result})."
            if details:
                message += f" {details}"
            message += f" Full log: {log_path}"
            self._installation_failed(message)
            return

        self.set_progress(1.0, "Installation complete.")
        GLib.idle_add(lambda: (self.show_page(6), False)[1])

    def _installation_failed(self, message):
        self.set_progress(0.0, message)
        GLib.idle_add(lambda: (self.install_return_btn.set_visible(True), False)[1])


class InstallerApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.arcos.installer", flags=Gio.ApplicationFlags.FLAGS_NONE)

    def do_activate(self):
        win = self.get_active_window() or InstallerWindow(self)
        win.present()


if __name__ == "__main__":
    InstallerApp().run()
