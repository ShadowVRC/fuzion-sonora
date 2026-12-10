#!/usr/bin/env bash
# plasma.sh — Milestone 1: builds and installs the org.arcos.shell Plasma/Shell package
# and wires up a second, NON-default Wayland session so it can be tested side by side with
# the existing Hyprland/MacShell session, which this script does not touch or remove.
#
# Run by build.sh via `source "$HERE/plasma.sh"`, immediately after `source
# "$HERE/desktop.sh"` — it relies on desktop.sh having already run in the same shell for
# $AIR, $PROFILE, $SKEL, $CONF and $SYS, exactly like desktop.sh relies on variables from
# build.sh itself.
#
# STATUS: every shell command below is standard (pacman/cmake/install/sed), same style as
# the rest of this repo's build scripts — but the whole script has only been read, never
# run: this container has no network access and no Qt6/KF6 development packages, so the
# `cmake --build`/`--install` step below has not been exercised even once. Expect to debug
# it on first real CI run; see PLASMA-MILESTONE-1.md for what to check if it fails.
set -euo pipefail

echo "==> [Plasma Milestone 1] Installing KDE Plasma 6 / KWin / KF6 packages (additive)"
add_packages() {   # same helper pattern as desktop.sh's add_packages
  for p in "$@"; do
    grep -qx "$p" "$PROFILE/packages.x86_64" 2>/dev/null || echo "$p" >> "$PROFILE/packages.x86_64"
  done
}
add_packages plasma-workspace kwin sddm-kcm kscreen plasma-nm plasma-pa powerdevil \
  polkit-kde-agent kactivitymanagerd breeze breeze-icons kde-cli-tools kwayland-integration \
  plasma5support extra-cmake-modules
# NOTE: Qt.labs.platform (used by Theme.qml/Desktop.qml) is NOT a separate Arch package --
# unlike Debian's qml6-module-qt-labs-platform, Arch bundles it into qt6-declarative, which
# packages.txt already installs for Hyprland. An earlier round of this script incorrectly
# added a nonexistent "qt6-labs-platform" package here; confirmed removed, verified against
# the Arch package database rather than reasoned from memory.

echo "==> [Plasma Milestone 1] Building the org.arcos.shell package (needs Qt6/KF6 dev packages at CI build time)"
pacman -S --noconfirm --needed cmake extra-cmake-modules qt6-base qt6-declarative kpackage \
  >/dev/null 2>&1 || echo "    WARNING: could not install the KPackage build dependencies here; skipping the package build."

if command -v cmake >/dev/null 2>&1 && pkg-config --exists Qt6Core 2>/dev/null; then
  BUILD=/tmp/arcshell-build
  rm -rf "$BUILD"
  cmake -S "$HERE/packaging" -B "$BUILD" -DCMAKE_INSTALL_PREFIX=/usr
  cmake --build "$BUILD"
  DESTDIR="$AIR" cmake --install "$BUILD"
  echo "    org.arcos.shell installed into the image at /usr/share/plasma/shells/org.arcos.shell"
else
  echo "    WARNING: Qt6/KF6 build tools unavailable; copying the package source as-is so it's at least present on disk."
  mkdir -p "$AIR/usr/share/plasma/shells/org.arcos.shell"
  cp -a "$HERE/packaging/arcshell/." "$AIR/usr/share/plasma/shells/org.arcos.shell/"
  find "$AIR/usr/share/plasma/shells/org.arcos.shell" -name CMakeLists.txt -delete
fi

echo "==> [Plasma Milestone 1] Installing the ArcOS color schemes"
install -Dm644 "$HERE/color-schemes/ArcOSDark.colors"  "$AIR/usr/share/color-schemes/ArcOSDark.colors"
install -Dm644 "$HERE/color-schemes/ArcOSLight.colors" "$AIR/usr/share/color-schemes/ArcOSLight.colors"

echo "==> [Plasma Milestone 1] Adding the ArcOS-on-Plasma session and a stock recovery session"
install -Dm644 "$HERE/session/arcos-sonora-plasma.desktop"          "$AIR/usr/share/wayland-sessions/arcos-sonora-plasma.desktop"
install -Dm644 "$HERE/session/arcos-sonora-plasma-recovery.desktop" "$AIR/usr/share/wayland-sessions/arcos-sonora-plasma-recovery.desktop"
install -Dm755 "$HERE/session/arcos-session-plasma"                 "$AIR/usr/local/bin/arcos-session-plasma"
install -Dm755 "$HERE/session/arcos-switch-session"                 "$AIR/usr/local/bin/arcos-switch-session"
install -Dm755 "$HERE/session/arcos-plasmashell-wrapper"            "$AIR/usr/local/bin/arcos-plasmashell-wrapper"
# The actual drop-in template lives under /usr/share/arcos/ -- arcos-switch-session copies
# it into liveuser's own systemd --user config only when switching INTO the "plasma"
# session (and removes it otherwise), so it never affects plasma-recovery or Hyprland.
# NOTE: config-seed/plasmashellrc (seeded here in the previous round) is GONE. It was
# already flagged as an unverified guess at a plasmashellrc config key; it's actively
# removed now, not just unused, because leaving it in place could make the new
# plasma-recovery session load ArcShell too if that key happened to be real -- exactly
# the failure mode the recovery session exists to rule out.
install -Dm644 "$HERE/session/plasma-plasmashell-arcshell.conf"     "$AIR/usr/share/arcos/plasma-plasmashell-arcshell.conf"

echo "==> [Plasma Milestone 1] Extending arcos-theme to also drive Plasma's colour scheme and wallpaper when present"
# desktop.sh already generated $AIR/usr/local/bin/arcos-theme (heredoc, step 7). This
# appends two conditional calls just before its final "exit 0" — conditional on the
# relevant Plasma CLI tools actually being on $PATH, so this is a no-op under Hyprland.
THEME_SCRIPT="$AIR/usr/local/bin/arcos-theme"
if [ -f "$THEME_SCRIPT" ] && grep -qx "exit 0" "$THEME_SCRIPT"; then
  python3 - "$THEME_SCRIPT" <<'PATCHPY'
import sys
path = sys.argv[1]
text = open(path, encoding="utf-8").read()
addition = (
    '# --- Added by plasma.sh (Milestone 1): keep Plasma in sync when it is the running session ---\n'
    'if command -v plasma-apply-colorscheme >/dev/null 2>&1; then\n'
    '  plasma-apply-colorscheme "$( [ "$mode" = dark ] && echo ArcOSDark || echo ArcOSLight )" 2>/dev/null || true\n'
    'fi\n'
    'if command -v plasma-apply-wallpaperimage >/dev/null 2>&1; then\n'
    '  plasma-apply-wallpaperimage "$img" 2>/dev/null || true\n'
    'fi\n'
    'exit 0'
)
if "Added by plasma.sh" not in text:
    text = text.replace("exit 0", addition, 1)
    open(path, "w", encoding="utf-8").write(text)
    print("    patched arcos-theme")
else:
    print("    arcos-theme already patched; skipping")
PATCHPY
else
  echo "    WARNING: arcos-theme not found or didn't match the expected shape; skipped the patch (manual follow-up needed)."
fi

cat >> "$PROFILE/profiledef.sh" <<'EOF'
file_permissions+=(["/usr/local/bin/arcos-session-plasma"]="0:0:755")
file_permissions+=(["/usr/local/bin/arcos-switch-session"]="0:0:755")
file_permissions+=(["/usr/local/bin/arcos-plasmashell-wrapper"]="0:0:755")
EOF

echo "==> [Plasma Milestone 1] Done (Hyprland/MacShell remains the default autologin session)"
