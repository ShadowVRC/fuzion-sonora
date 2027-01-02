#!/usr/bin/env bash
# desktop.sh - ArcOS Sonora desktop: stock KDE Plasma 6 (Wayland) with the ArcOS design layered on top.
# Sourced by build.sh, which provides: HERE, PROFILE, AIR
set -euo pipefail

SKEL="$AIR/etc/skel"
CONF="$SKEL/.config"
SYS="$AIR/etc/systemd/system"
WALL="$AIR/usr/share/backgrounds/arcos-sonora"
BIN="$AIR/usr/local/bin"
mkdir -p "$CONF/autostart" "$BIN" "$WALL" "$SYS/multi-user.target.wants" "$AIR/etc/sddm.conf.d"

command -v python3 >/dev/null 2>&1 || pacman -S --noconfirm --needed python

echo "==> ArcOS design assets: wallpapers, color schemes, icons, logo"
for f in Sonora-Light.png Sonora-Dark.png; do
  [ -f "$HERE/$f" ] || { echo "ERROR: $f is missing from the repo."; exit 1; }
  install -Dm644 "$HERE/$f" "$WALL/$f"
done
for f in ArcOSDark ArcOSLight; do
  install -Dm644 "$HERE/color-schemes/$f.colors" "$AIR/usr/share/color-schemes/$f.colors"
done
ICONS="$AIR/usr/share/icons/ArcOS-Sonora"
python3 "$HERE/arcos_icons.py" "$ICONS"
mkdir -p "$AIR/usr/share/arcos/logo"
cp "$ICONS/logo/"*.svg "$AIR/usr/share/arcos/logo/"
rm -rf "$ICONS/logo"

echo "==> Installing custom ArcOS Plasma 6 applets, lock screen, and SDDM theme"
mkdir -p "$AIR/usr/share/plasma/plasmoids" \
         "$AIR/usr/share/plasma/look-and-feel" \
         "$AIR/usr/share/sddm/themes"
cp -r "$HERE/plasma-shell/applets/"* "$AIR/usr/share/plasma/plasmoids/"
cc="$AIR/usr/share/plasma/plasmoids/org.arcos.controlcenter/contents/ui"
grep -q "MainView" "$cc/main.qml" && [ -f "$cc/MainView.qml" ] || {
  echo "ERROR: plasma-shell/applets/org.arcos.controlcenter/contents/ui is out of date in the repo."; exit 1; }
# The ArcOS look-and-feel: only a plain black splash that Plasma fades out over the desktop.
# Written here so the build does not depend on a folder in the repository.
LNF="$AIR/usr/share/plasma/look-and-feel/org.arcos.desktop"
mkdir -p "$LNF/contents/splash"
cat > "$LNF/metadata.json" <<'EOF'
{
  "KPackageStructure": "Plasma/LookAndFeel",
  "KPlugin": { "Id": "org.arcos.desktop", "Name": "ArcOS Sonora", "Version": "1.0",
               "Authors": [ { "Name": "Fuzion" } ], "License": "GPL-2.0-or-later" }
}
EOF
cat > "$LNF/contents/splash/Splash.qml" <<'EOF'
import QtQuick
Rectangle { color: "black"; property int stage }
EOF
cp -r "$HERE/plasma-shell/sddm-theme/arcos-sonora" "$AIR/usr/share/sddm/themes/arcos-sonora"
# The ArcOS lock screen: used by the login screen, and copied over Plasma's own screen lock
install -m644 "$HERE/plasma-shell/lock/ArcLock.qml" "$AIR/usr/share/sddm/themes/arcos-sonora/ArcLock.qml"
install -Dm644 "$HERE/plasma-shell/lock/ArcLock.qml" "$AIR/usr/share/arcos/lock/ArcLock.qml"
install -Dm644 "$HERE/plasma-shell/lock/LockScreen.qml" "$AIR/usr/share/arcos/lock/LockScreen.qml"

echo "==> ArcOS Plasma theme (frosted dock and popups) and volume/brightness pop-up"
python3 "$HERE/arcos_plasma_theme.py" "$AIR/usr/share/plasma/desktoptheme/arcos"
mkdir -p "$AIR/usr/share/arcos/osd"
install -Dm644 "$HERE/plasma-shell/logout/Logout.qml" "$AIR/usr/share/arcos/logout/Logout.qml"
cp "$HERE/plasma-shell/osd/"* "$AIR/usr/share/arcos/osd/"

# The installed system takes packages from Arch's archive as it was on the day of this build,
# so Plasma cannot update underneath ArcOS (see arcos_installer.py)
mkdir -p "$AIR/usr/share/arcos"
date -u +%Y/%m/%d > "$AIR/usr/share/arcos/snapshot-date"

echo "==> Branding ArcOS Sonora OS identity"
cat > "$AIR/etc/os-release" <<'EOF'
NAME="ArcOS Sonora"
PRETTY_NAME="ArcOS Sonora"
ID=arcos
ID_LIKE=arch
BUILD_ID=rolling
ANSI_COLOR="38;2;242;138;123"
HOME_URL="https://github.com/ShadowVRC/fuzion-sonora"
EOF

echo "==> Installing custom ArcOS Settings app (replaces KDE System Settings)"
mkdir -p "$AIR/usr/local/lib/arcos" "$AIR/usr/share/applications" "$SKEL/.local/share/applications"
# ArcOS Software Center
for f in "$HERE"/store/*.py "$HERE"/store/*.qml; do
  install -Dm644 "$f" "$AIR/usr/local/lib/arcos/store/$(basename "$f")"
done
mkdir -p "$BIN" "$AIR/usr/share/applications"
printf '#!/bin/sh\nexec python3 /usr/local/lib/arcos/store/main.py "$@"\n' > "$BIN/arcos-store"
printf '[Desktop Entry]\nType=Application\nName=Software Center\nExec=arcos-store\nIcon=system-software-install\nCategories=System;\n' > "$AIR/usr/share/applications/org.arcos.store.desktop"
echo 'file_permissions+=(["/usr/local/bin/arcos-store"]="0:0:755")' >> "$PROFILE/profiledef.sh"

install -Dm644 "$HERE/arcos_common.py"   "$AIR/usr/local/lib/arcos/arcos_common.py"
install -Dm644 "$HERE/arcos_ui.py"       "$AIR/usr/local/lib/arcos/arcos_ui.py"
install -Dm755 "$HERE/arcos_settings.py" "$AIR/usr/local/lib/arcos/arcos_settings.py"
install -Dm644 "$HERE/arcos_drivers.py"  "$AIR/usr/local/lib/arcos/arcos_drivers.py"
install -Dm644 "$HERE/arcos_cc.py"       "$AIR/usr/local/lib/arcos/arcos_cc.py"
printf '#!/bin/sh\nexec python3 /usr/local/lib/arcos/arcos_cc.py "$@"\n' > "$BIN/arcos-cc"
cat > "$BIN/arcos-settings" <<'EOF'
#!/bin/sh
exec python3 /usr/local/lib/arcos/arcos_settings.py "$@"
EOF
# Match GTK application_id (org.arcos.settings) so the dock never opens a second "W" icon
cat > "$AIR/usr/share/applications/org.arcos.settings.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Settings
Comment=Configure ArcOS Sonora
Exec=/usr/local/bin/arcos-settings
Icon=arcos-settings
StartupWMClass=org.arcos.settings
Categories=Settings;System;
Terminal=false
EOF

echo "==> Installing ArcOS Sonora graphical installer (Cutefish-inspired)"
install -Dm755 "$HERE/arcos_installer.py" "$AIR/usr/local/lib/arcos/arcos_installer.py"
install -Dm644 "$HERE/arcos_disk.py" "$AIR/usr/local/lib/arcos/arcos_disk.py"
install -Dm644 "$HERE/packages.txt" "$AIR/usr/share/arcos/installer-packages.txt"
cat > "$BIN/arcos-installer" <<'EOF'
#!/bin/sh
exec python3 /usr/local/lib/arcos/arcos_installer.py "$@"
EOF
cat > "$AIR/usr/share/applications/org.arcos.installer.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=Install ArcOS Sonora
Comment=Install ArcOS Sonora to your computer
Exec=/usr/local/bin/arcos-installer
Icon=system-software-install
StartupWMClass=org.arcos.installer
Categories=System;
Terminal=false
EOF
# Replace KDE System Settings: every way of opening it now opens ArcOS Settings.
# /usr/local comes before /usr in both PATH and the application search path.
cat > "$BIN/systemsettings" <<'EOF'
#!/bin/sh
# Stand-in for KDE System Settings: opens the matching ArcOS Settings page.
page=""
for a in "$@"; do
  case "$a" in
    *kcm_networkmanagement*) page=network ;;
    *kcm_bluetooth*) page=bluetooth ;;
    *kcm_kscreen*|*kcm_nightlight*) page=display ;;
    *kcm_pulseaudio*) page=sound ;;
    *kcm_powerdevil*|*kcm_energy*) page=power ;;
    *kcm_colors*|*kcm_lookandfeel*|*kcm_icons*|*kcm_fonts*) page=appearance ;;
    *kcm_keyboard*|*kcm_mouse*|*kcm_touchpad*) page=input ;;
    *kcm_keys*) page=shortcuts ;;
    *kcm_access*) page=access ;;
    *kcm_componentchooser*|*kcm_filetypes*) page=defaults ;;
    *kcm_autostart*) page=startup ;;
    *kcm_screenlocker*) page=lock ;;
    *kcm_clock*) page=datetime ;;
    *kcm_regionandlang*) page=language ;;
    *kcm_about*) page=about ;;
    *kcm_kwin*|*kcm_animations*) page=effects ;;
  esac
done
if [ -n "$page" ]; then exec /usr/local/bin/arcos-settings --page "$page"; fi
exec /usr/local/bin/arcos-settings
EOF
# kcmshell6 is also used by apps for their own dialogs, so only settings we have are redirected
cat > "$BIN/kcmshell6" <<'EOF'
#!/bin/sh
for a in "$@"; do
  case "$a" in
    *kcm_networkmanagement*|*kcm_bluetooth*|*kcm_kscreen*|*kcm_nightlight*|*kcm_pulseaudio*|*kcm_powerdevil*|*kcm_colors*|*kcm_lookandfeel*|*kcm_keyboard*|*kcm_mouse*|*kcm_touchpad*|*kcm_clock*|*kcm_regionandlang*)
      exec /usr/local/bin/systemsettings "$a" ;;
  esac
done
exec /usr/bin/kcmshell6 "$@"
EOF
mkdir -p "$AIR/usr/local/share/applications"
for n in systemsettings kdesystemsettings; do
  printf '[Desktop Entry]\nType=Application\nName=Settings\nExec=/usr/local/bin/systemsettings\nIcon=arcos-settings\nNoDisplay=true\n' \
    > "$AIR/usr/local/share/applications/$n.desktop"
done

# Keep only ArcOS looks: remove the extra KDE themes and wallpapers, and hide KDE's own helper apps.
# A pacman hook repeats this after updates so they do not come back.
echo "==> Removing extra KDE themes, wallpapers and menu entries"
mkdir -p "$AIR/etc/pacman.d/hooks"
cat > "$BIN/arcos-clean-defaults" <<'EOF'
#!/bin/sh
rm -rf /usr/share/wallpapers/* \
  /usr/share/sddm/themes/breeze /usr/share/sddm/themes/elarun /usr/share/sddm/themes/maldives /usr/share/sddm/themes/maya \
  /usr/share/plasma/look-and-feel/org.kde.breezedark.desktop /usr/share/plasma/look-and-feel/org.kde.breezetwilight.desktop \
  /usr/share/plasma/desktoptheme/breeze-light /usr/share/plasma/desktoptheme/breeze-dark \
  /usr/share/color-schemes/Breeze*.colors
mkdir -p /usr/local/share/applications
for n in org.kde.kinfocenter org.kde.plasma-welcome org.kde.khelpcenter org.kde.kmenuedit org.kde.discover org.kde.plasma.emojier; do
  [ -f "/usr/share/applications/$n.desktop" ] || continue
  printf '[Desktop Entry]\nType=Application\nName=%s\nExec=true\nNoDisplay=true\n' "$n" > "/usr/local/share/applications/$n.desktop"
done
# Make the ArcOS taskbar Plasma's one and only default panel
t=/usr/share/plasma/layout-templates/org.kde.plasma.desktop.defaultPanel/contents/layout.js
[ -f "$t" ] && cp /usr/share/arcos/panel-layout.js "$t"
# Replace KDE's screen lock with the ArcOS one (this is the folder Plasma actually reads)
d=/usr/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen
if [ -d "$d" ]; then
  rm -rf "$d"/*
  cp /usr/share/arcos/lock/ArcLock.qml /usr/share/arcos/lock/LockScreen.qml "$d"/
fi
# ArcOS log-out screen in place of Plasma's
l=/usr/share/plasma/shells/org.kde.plasma.desktop/contents/logout
if [ -f /usr/share/arcos/logout/Logout.qml ] && [ -d "$l" ]; then
  cp /usr/share/arcos/logout/Logout.qml "$l/Logout.qml"
fi
# ArcOS volume/brightness pop-up. Plasma builds its own into a module, so point the module at ours.
# Runs again from the pacman hook, because an update restores Plasma's files.
m=/usr/lib/qt6/qml/org/kde/plasma/workspace/osd
if [ -f "$m/qmldir" ] && [ -d /usr/share/arcos/osd ]; then
  mkdir -p "$m/arcos" && cp /usr/share/arcos/osd/* "$m/arcos/"
  sed -i '/^prefer /d; s#^Osd \([0-9.]*\) .*#Osd \1 arcos/Osd.qml#; s#^OsdItem \([0-9.]*\) .*#OsdItem \1 arcos/OsdItem.qml#' "$m/qmldir"
fi
exit 0
EOF
mkdir -p "$AIR/usr/share/arcos"
install -m644 "$HERE/plasma-shell/panel-layout.js" "$AIR/usr/share/arcos/panel-layout.js"
cat > "$AIR/etc/pacman.d/hooks/zz-arcos-clean.hook" <<'EOF'
[Trigger]
Operation = Install
Operation = Upgrade
Type = Path
Target = usr/share/wallpapers/*
Target = usr/share/sddm/themes/*
Target = usr/share/plasma/*
Target = usr/share/color-schemes/*
Target = usr/share/applications/*
Target = usr/lib/qt6/qml/org/kde/plasma/workspace/osd/*

[Action]
Description = Keeping only the ArcOS Sonora themes
When = PostTransaction
Exec = /bin/sh -c "test ! -f /usr/local/bin/arcos-clean-defaults || sh /usr/local/bin/arcos-clean-defaults"
EOF

echo "==> Installing fast app-discovery helper (arcos-apps) for Spotlight launcher"
cat > "$BIN/arcos-apps" <<'EOF'
#!/usr/bin/env python3
"""Fast JSON app list scanner for org.arcos.launcher."""
import configparser, glob, json, os, re

DIRS = [
    os.path.expanduser("~/.local/share/applications"),
    "/usr/share/applications",
    "/var/lib/flatpak/exports/share/applications",
]

def classify(name, cats, comment):
    s = f"{name} {cats} {comment}".lower()
    if any(k in s for k in ("webbrowser", "browser", "chromium", "firefox", "brave")): return "Browsers"
    if any(k in s for k in ("network", "chat", "email", "discord", "telegram", "neochat", "kmail")): return "Communication"
    if any(k in s for k in ("audiovideo", "audio", "video", "music", "vlc", "gwenview", "camera", "kamoso", "media", "graphics")): return "Media"
    if any(k in s for k in ("game", "steam", "lutris", "heroic", "wine", "proton")): return "Games"
    if any(k in s for k in ("development", "terminal", "konsole", "kate", "code", "git", "python", "ide")): return "Dev"
    return "Productivity"

seen = set()
apps = []
for d in DIRS:
    if not os.path.isdir(d): continue
    for path in sorted(glob.glob(os.path.join(d, "*.desktop"))):
        bn = os.path.basename(path)
        if bn in ("systemsettings.desktop", "kdesystemsettings.desktop", "org.kde.plasma-settings.desktop"):
            continue
        cp = configparser.ConfigParser(interpolation=None)
        try:
            cp.read(path, encoding="utf-8")
        except Exception:
            continue
        if not cp.has_section("Desktop Entry"): continue
        e = cp["Desktop Entry"]
        if e.get("Type", "") != "Application": continue
        if e.get("NoDisplay", "").lower() == "true" or e.get("Hidden", "").lower() == "true": continue
        name = e.get("Name", "").strip()
        ex = re.sub(r"\s+%[fFuUdDnNickvm]", "", e.get("Exec", "")).strip()
        if not name or not ex or name.lower() in seen: continue
        seen.add(name.lower())
        comment = e.get("Comment", "").strip()
        cats = e.get("Categories", "").strip()
        apps.append({
            "name": name,
            "comment": comment,
            "icon": e.get("Icon", "application-x-executable").strip(),
            "exec": ex,
            "terminal": e.get("Terminal", "").lower() == "true",
            "category": classify(name, cats, comment),
        })

apps.sort(key=lambda a: a["name"].lower())
print(json.dumps(apps))
EOF

echo "==> Plasma defaults for new users (Light mode + snappy performance)"
printf '[Theme]\nname=arcos\n' > "$CONF/plasmarc"
cat > "$CONF/kdeglobals" <<'EOF'
[Icons]
Theme=ArcOS-Sonora

[General]
ColorScheme=ArcOSLight
font=Inter,10,-1,5,400,0,0,0,0,0

[KDE]
AnimationDurationFactor=1.0
EOF
printf '[Basic Settings]\nIndexing-Enabled=false\n' > "$CONF/baloofilerc"
printf '[KSplash]\nEngine=KSplashQML\nTheme=org.arcos.desktop\n' > "$CONF/ksplashrc"   # black fade into the desktop

cat > "$CONF/kscreenlockerrc" <<'EOF'
[Greeter]
Theme=org.arcos.desktop

[Greeter][Wallpaper][org.kde.image][General]
Image=file:///usr/share/backgrounds/arcos-sonora/Sonora-Light.png
EOF

# Bind Super (Meta) key to activate the ArcOS Spotlight launcher + low-latency compositor
cat > "$CONF/kwinrc" <<'EOF'
[ModifierOnlyShortcuts]
Meta=org.kde.plasmashell,/PlasmaShell,org.kde.PlasmaShell,activateLauncherMenu

[Compositing]
LatencyPolicy=Low
AnimationSpeed=3
EOF

# SDDM login theme
printf '[Theme]\nCurrent=arcos-sonora\n' > "$AIR/etc/sddm.conf.d/20-arcos-theme.conf"

# Unified dark/light mode switcher (switches color scheme, desktop wallpaper, and lock screen wallpaper)
cat > "$BIN/arcos-theme" <<'EOF'
#!/bin/sh
# Usage: arcos-theme [dark|light|toggle]
STATE="$HOME/.config/arcos/mode"
mkdir -p "$HOME/.config/arcos"
cur="$(cat "$STATE" 2>/dev/null || echo light)"
case "${1:-toggle}" in
  dark)   mode=dark ;;
  light)  mode=light ;;
  toggle) [ "$cur" = dark ] && mode=light || mode=dark ;;
  *) echo "Usage: arcos-theme [dark|light|toggle]" >&2; exit 1 ;;
esac
echo "$mode" > "$STATE"
if [ "$mode" = dark ]; then
  scheme="ArcOSDark"
  wall="/usr/share/backgrounds/arcos-sonora/Sonora-Dark.png"
else
  scheme="ArcOSLight"
  wall="/usr/share/backgrounds/arcos-sonora/Sonora-Light.png"
fi
plasma-apply-colorscheme "$scheme" 2>/dev/null || true
plasma-apply-wallpaperimage "$wall" 2>/dev/null || true
kwriteconfig6 --file kscreenlockerrc --group Greeter --group Wallpaper --group org.kde.image --group General --key Image "file://$wall" 2>/dev/null || true
EOF

# Color scheme, floating dock layout, and wallpaper are applied with Plasma's own tools once the desktop is up.
cat > "$BIN/arcos-first-login" <<'EOF'
#!/bin/sh
D="$HOME/.config/arcos"; L="$HOME/.cache/arcos"; mkdir -p "$D" "$L"
[ -e "$D/first-login-done" ] && exit 0
exec >>"$L/first-login.log" 2>&1
echo "=== $(date) first login"
# The taskbar is not created here: Plasma builds it itself from our default panel layout.
/usr/local/bin/arcos-theme light || echo "color scheme not applied"
i=0
while [ $i -lt 20 ]; do
  if plasma-apply-wallpaperimage /usr/share/backgrounds/arcos-sonora/Sonora-Light.png; then
    : > "$D/first-login-done"; exit 0
  fi
  i=$((i+1)); sleep 0.5
done
echo "wallpaper not applied; will retry at next login"
EOF
cat > "$CONF/autostart/arcos-first-login.desktop" <<'EOF'
[Desktop Entry]
Type=Application
Name=ArcOS first login
Exec=/usr/local/bin/arcos-first-login
OnlyShowIn=KDE;
NoDisplay=true
EOF

cat > "$BIN/arcos-diagnose" <<'EOF'
#!/bin/sh
# Run from a terminal or TTY: arcos-diagnose   (writes ~/arcos-diagnose.txt)
OUT="$HOME/arcos-diagnose.txt"
{
  echo "== ArcOS diagnose $(date)"
  echo "-- virtual machine: $(systemd-detect-virt 2>/dev/null)"
  lspci -k 2>/dev/null | grep -iA3 -E 'vga|3d|display'
  pacman -Q plasma-workspace plasma-desktop kwin mesa 2>&1
  echo "-- processes"; pgrep -a 'kwin|plasmashell|sddm'
  echo "-- first login log"; cat "$HOME/.cache/arcos/first-login.log" 2>&1
  echo "-- journal"
  sudo -n journalctl -b --no-pager 2>&1 | grep -iE 'kwin|plasmashell|sddm|drm|wayland|coredump|segfault' | tail -n 200
} > "$OUT" 2>&1
tail -n 40 "$OUT"
echo; echo "Full report saved to $OUT"
EOF

cat >> "$AIR/etc/xdg/mimeapps.list" <<'EOF'
inode/directory=org.kde.dolphin.desktop
text/html=chromium.desktop
x-scheme-handler/http=chromium.desktop
x-scheme-handler/https=chromium.desktop
EOF

echo "==> Live user"
cat > "$BIN/arcos-liveuser-setup" <<'EOF'
#!/bin/sh
mkdir -p /home/liveuser
cp -rn /etc/skel/. /home/liveuser/
chown -R liveuser:liveuser /home/liveuser
echo 'liveuser:arcos' | chpasswd 2>/dev/null || true
EOF
cat > "$SYS/arcos-liveuser-setup.service" <<'EOF'
[Unit]
Description=Prepare the live session user
After=systemd-sysusers.service systemd-tmpfiles-setup.service
Before=display-manager.service

[Service]
Type=oneshot
ExecStart=/bin/sh /usr/local/bin/arcos-liveuser-setup

[Install]
WantedBy=multi-user.target
EOF
ln -sf /etc/systemd/system/arcos-liveuser-setup.service "$SYS/multi-user.target.wants/arcos-liveuser-setup.service"
ln -sf /usr/lib/systemd/system/power-profiles-daemon.service "$SYS/multi-user.target.wants/power-profiles-daemon.service"
# Performance: don't stall boot waiting for DHCP/network-online
ln -sf /dev/null "$SYS/NetworkManager-wait-online.service"

echo "==> Autologin into the stock Plasma Wayland session"
# Read the session file name from Arch's package database instead of assuming it.
pacman -Fy --noconfirm >/dev/null
SESSION_FILE=$(pacman -Fl plasma-workspace | grep -oE 'usr/share/wayland-sessions/[^ ]+\.desktop' | head -n 1 || true)
[ -n "$SESSION_FILE" ] || { echo "ERROR: no Wayland session file listed for plasma-workspace."; exit 1; }
SESSION=$(basename "$SESSION_FILE" .desktop)
echo "    session: $SESSION"
echo "$SESSION" > "$AIR/usr/share/arcos/session"

# First-start setup assistant (shown once on an installed system)
mkdir -p "$AIR/usr/share/arcos/setup"
install -m644 "$HERE/setup/arcos-setup.html" "$HERE/setup/bridge.js" "$HERE/setup/install-setup.sh" "$AIR/usr/share/arcos/setup/"
install -Dm644 "$HERE/arcos_setup.py"        "$AIR/usr/local/lib/arcos/arcos_setup.py"
install -Dm644 "$HERE/arcos_setup_helper.py" "$AIR/usr/local/lib/arcos/arcos_setup_helper.py"
printf '#!/bin/sh\nexec python3 /usr/local/lib/arcos/arcos_setup.py\n' > "$BIN/arcos-setup"
printf '#!/bin/sh\nexec python3 /usr/local/lib/arcos/arcos_setup_helper.py\n' > "$BIN/arcos-setup-helper"
printf '#!/bin/sh\nexec dbus-run-session kwin_wayland --no-lockscreen --no-global-shortcuts --exit-with-session /usr/local/bin/arcos-setup\n' > "$BIN/arcos-setup-session"
install -m755 "$HERE/setup/arcos-setup-cleanup" "$BIN/arcos-setup-cleanup"
printf '[Autologin]\nUser=liveuser\nSession=%s\nRelogin=true\n' "$SESSION" > "$AIR/etc/sddm.conf.d/10-autologin.conf"

for s in arcos-first-login arcos-diagnose arcos-liveuser-setup arcos-theme arcos-settings arcos-apps arcos-installer arcos-cc systemsettings kcmshell6 arcos-clean-defaults arcos-setup arcos-setup-helper arcos-setup-session arcos-setup-cleanup; do
  echo "file_permissions+=([\"/usr/local/bin/$s\"]=\"0:0:755\")" >> "$PROFILE/profiledef.sh"
done
source "$HERE/boot.sh"

echo "==> Desktop setup done"
