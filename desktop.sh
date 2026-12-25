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
cp -r "$HERE/plasma-shell/lockscreen/org.arcos.desktop" "$AIR/usr/share/plasma/look-and-feel/org.arcos.desktop"
cp -r "$HERE/plasma-shell/sddm-theme/arcos-sonora" "$AIR/usr/share/sddm/themes/arcos-sonora"

echo "==> Plasma defaults for new users"
cat > "$CONF/kdeglobals" <<'EOF'
[Icons]
Theme=ArcOS-Sonora

[General]
ColorScheme=ArcOSLight
font=Inter,10,-1,5,400,0,0,0,0,0
EOF
printf '[KSplash]\nEngine=none\nTheme=None\n' > "$CONF/ksplashrc"   # no KDE splash screen

cat > "$CONF/kscreenlockerrc" <<'EOF'
[Greeter]
Theme=org.arcos.desktop

[Greeter][Wallpaper][org.kde.image][General]
Image=file:///usr/share/backgrounds/arcos-sonora/Sonora-Light.png
EOF

# Bind Super (Meta) key to activate the ArcOS Spotlight launcher
cat > "$CONF/kwinrc" <<'EOF'
[ModifierOnlyShortcuts]
Meta=org.kde.plasmashell,/PlasmaShell,org.kde.PlasmaShell,activateLauncherMenu
EOF

# SDDM login theme
printf '[Theme]\nCurrent=arcos-sonora\n' > "$AIR/etc/sddm.conf.d/20-arcos-theme.conf"

# Unified dark/light mode switcher (switches color scheme, desktop wallpaper, and lock screen wallpaper)
cat > "$BIN/arcos-theme" <<'EOF'
#!/bin/sh
# Usage: arcos-theme [dark|light|toggle]
STATE="$HOME/.config/arcos/theme"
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
# ArcOS floating bottom dock: centered Spotlight launcher + pinned/running apps, right Control Center + Notifications/Clock
panel='panels().forEach(function (p) { p.remove(); });
var p = new Panel;
p.location = "bottom";
p.height = 54;
p.floating = true;
p.hiding = "none";
p.alignment = "center";
p.addWidget("org.kde.plasma.panelspacer");
var l = p.addWidget("org.arcos.launcher");
l.globalShortcut = "Alt+F1";
var t = p.addWidget("org.kde.plasma.icontasks");
t.currentConfigGroup = ["General"];
t.writeConfig("launchers", [
    "applications:org.kde.dolphin.desktop",
    "applications:chromium.desktop",
    "applications:org.kde.konsole.desktop",
    "applications:systemsettings.desktop"
]);
p.addWidget("org.kde.plasma.panelspacer");
p.addWidget("org.arcos.controlcenter");
p.addWidget("org.arcos.notifications");'
busctl --user call org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell evaluateScript s "$panel" || echo "taskbar layout not applied"
/usr/local/bin/arcos-theme light || echo "color scheme not applied"
i=0
while [ $i -lt 15 ]; do
  if plasma-apply-wallpaperimage /usr/share/backgrounds/arcos-sonora/Sonora-Light.png; then
    : > "$D/first-login-done"; exit 0
  fi
  i=$((i+1)); sleep 2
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

echo "==> Autologin into the stock Plasma Wayland session"
# Read the session file name from Arch's package database instead of assuming it.
pacman -Fy --noconfirm >/dev/null
SESSION_FILE=$(pacman -Fl plasma-workspace | grep -oE 'usr/share/wayland-sessions/[^ ]+\.desktop' | head -n 1 || true)
[ -n "$SESSION_FILE" ] || { echo "ERROR: no Wayland session file listed for plasma-workspace."; exit 1; }
SESSION=$(basename "$SESSION_FILE" .desktop)
echo "    session: $SESSION"
printf '[Autologin]\nUser=liveuser\nSession=%s\nRelogin=true\n' "$SESSION" > "$AIR/etc/sddm.conf.d/10-autologin.conf"

for s in arcos-first-login arcos-diagnose arcos-liveuser-setup arcos-theme; do
  echo "file_permissions+=([\"/usr/local/bin/$s\"]=\"0:0:755\")" >> "$PROFILE/profiledef.sh"
done
source "$HERE/boot.sh"

echo "==> Desktop setup done"
