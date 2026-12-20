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
# STATUS: every shell command below is standard (pacman/install/sed/python3), same style
# as the rest of this repo's build scripts — but the whole script has only been read,
# never run: this container has no network access and no Qt6/KF6 packages, so none of it
# has been exercised on a real Arch machine. As of this round, the org.arcos.shell package
# is built by copying the REAL installed org.kde.plasma.desktop package (verified present
# on the actual CI build machine, not assumed) rather than compiling hand-written QML --
# see PLASMA-MILESTONE-1.md, "Test #4", for why. Expect to debug the python3 metadata
# patch step on first real CI run if the plasma-desktop package layout ever changes.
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

# --- Reference/fallback package (PERMANENT, not a temporary diagnostic -- see
# PLASMA-MILESTONE-1.md, "Test #4: stop guessing the shell package layout") ---
# org.arcos.shell's metadata.json doesn't set X-Plasma-FallbackPackage, so libplasma's
# ShellPackage structure falls back to "org.kde.plasma.desktop" for any file role our
# package doesn't supply -- confirmed from libplasma's current shellpackage.cpp source.
# Installing plasma-desktop here does two things: (1) gives the fallback lookup something
# to find, and (2) is now the DELIBERATE source of truth this script copies from below,
# instead of hand-authoring QML/CMake against half-remembered docs. Keep this installed
# permanently -- it is the mechanism, not a stopgap.
add_packages plasma-desktop

echo "==> [Plasma Milestone 1] Installing plasma-desktop on THIS BUILD MACHINE (not just queuing it for the ISO)"
# add_packages above only appends a name to packages.x86_64, which mkarchiso installs into
# the ISO's own chroot at the very end of build.sh -- it does nothing to this machine's own
# filesystem right now. To actually copy real files below, plasma-desktop has to be
# installed on the CI host directly, the same way desktop.sh does for quickshell just above
# in this same build (`pacman -S --noconfirm --needed quickshell ...`) so its load test can
# run. Fatal if this fails: unlike Quickshell's load test (report-only), everything below
# in this script depends on a real, installed copy existing right now.
pacman -S --noconfirm --needed plasma-desktop \
  || { echo "ERROR: could not install plasma-desktop on this build machine -- cannot verify or copy its real shell package. Not continuing with a guess instead."; exit 1; }

echo "==> [Plasma Milestone 1] Verifying the real org.kde.plasma.desktop shell package on this build machine"
REF_SHELL=/usr/share/plasma/shells/org.kde.plasma.desktop
if [ ! -d "$REF_SHELL" ]; then
  echo "ERROR: $REF_SHELL not found after installing plasma-desktop. This means the Arch"
  echo "       plasma-desktop package layout has changed, or the package failed to install."
  echo "       Not guessing a replacement -- fix the package install before continuing."
  exit 1
fi
echo "    Real shell package structure on this machine (ground truth, not assumed):"
find "$REF_SHELL" -maxdepth 2 | sed 's/^/      /'
echo "    Real metadata.json on this machine:"
cat "$REF_SHELL/metadata.json" | sed 's/^/      /'
for required in contents/defaults contents/layout.js; do
  [ -e "$REF_SHELL/$required" ] || echo "    NOTE: $REF_SHELL/$required not present on this build -- ArcShell will fall back to it from elsewhere or go without."
done

echo "==> [Plasma Milestone 1] Building org.arcos.shell as a verified copy of the real shell (no guessed QML)"
# Milestone 1 asks for a session that boots, shows a desktop surface, and switches windows
# normally -- not a finished ArcOS UI yet (that's Phase D). The lowest-risk way to get
# there without guessing private QML entry points (contents/views/*.qml, or wherever this
# exact Plasma point release puts them -- see $REF_SHELL/contents above for the real
# answer on this machine) is the same approach the real-world AeroThemePlasma shell plugin
# uses: copy the real, already-working default shell wholesale, then rename only its
# plugin Id. That guarantees every file role libplasma's ShellPackage structure expects is
# present and correctly named, because it's a byte-for-byte copy of a shell that is
# already known to load. The hand-authored QML/CMake package under packaging/arcshell/ from
# the previous round (Theme.qml, Desktop.qml, main.qml) is kept in the repo as reference
# material for the NEXT milestone (actual ArcOS taskbar/launcher), but is not installed by
# this script this round -- see PLASMA-MILESTONE-1.md for why.
rm -rf "$AIR/usr/share/plasma/shells/org.arcos.shell"
mkdir -p "$AIR/usr/share/plasma/shells/org.arcos.shell"
cp -a "$REF_SHELL/." "$AIR/usr/share/plasma/shells/org.arcos.shell/"

python3 - "$AIR/usr/share/plasma/shells/org.arcos.shell/metadata.json" <<'PATCHMETA'
import json
import sys
path = sys.argv[1]
with open(path, encoding="utf-8") as f:
    meta = json.load(f)
meta.setdefault("KPlugin", {})
meta["KPlugin"]["Id"] = "org.arcos.shell"
meta["KPlugin"]["Name"] = "ArcShell"
meta["KPlugin"]["Description"] = ("ArcOS Sonora desktop shell -- Milestone 1: a verified copy of the "
                                   "stock Plasma desktop shell under ArcOS's own plugin Id, so its "
                                   "config and layout are isolated from org.kde.plasma.desktop. The "
                                   "ArcOS taskbar/launcher UI replaces this shell's views in the next "
                                   "milestone.")
for key in ("Authors",):
    meta["KPlugin"][key] = [{"Name": "Fuzion"}]
with open(path, "w", encoding="utf-8") as f:
    json.dump(meta, f, indent=4)
    f.write("\n")
print("    patched metadata.json: KPlugin.Id = org.arcos.shell")
PATCHMETA

echo "==> [Plasma Milestone 1] Writing contents/layout.js (confirmed absent from the copied package -- see PLASMA-MILESTONE-1.md, Test #6)"
# Confirmed, not guessed: the live ISO showed neither contents/defaults nor
# contents/layout.js present after the Test #4/#5 copy, and /usr/share/wallpapers/ does not
# exist on this image at all (desktop.sh's NoExtract strips it) -- so whatever built-in
# fallback Plasma uses to create an initial desktop containment has no real wallpaper file
# to find. develop.kde.org/docs/plasma/scripting/api confirms: "on first run... the script
# called layout.js in the shell package will be executed" -- this is the documented
# mechanism, not an internal interface. The desktops()/wallpaperPlugin/currentConfigGroup
# API below, and the Panel API, are both taken verbatim from real, current examples on
# develop.kde.org/docs/plasma/scripting/examples and a working org.kde.solydk layout.js
# quoted on forum.kde.org -- not written from memory. Deliberately NOT touching
# contents/defaults this round: Plasma's existing fallback already creates *some* desktop
# containment with no defaults file present (that's why wallpaper-setting logic ran at all
# last test) -- desktops() below operates on whatever that already is, so there's nothing
# to gain from guessing the newer INI nesting syntax (`[Desktop][org.kde.plasma.desktop]`
# seen quoted in one historical bug report) without a way to verify it on this exact
# version.
cat > "$NEW_SHELL/contents/layout.js" <<'EOF'
// org.arcos.shell Milestone 1 default layout.
var allDesktops = desktops();
for (var i = 0; i < allDesktops.length; i++) {
    var d = allDesktops[i];
    d.wallpaperPlugin = "org.kde.image";
    d.currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];
    d.writeConfig("Image", "file:///usr/share/backgrounds/arcos-sonora/Sonora-Dark.png");
}

var panel = new Panel;
panel.location = "bottom";
panel.height = 44;
panel.addWidget("org.kde.plasma.kickoff");
panel.addWidget("org.kde.plasma.taskmanager");
panel.addWidget("org.kde.plasma.systemtray");
panel.addWidget("org.kde.plasma.digitalclock");
EOF
echo "    wrote contents/layout.js: wallpaper -> Sonora-Dark.png, bottom panel (kickoff/taskmanager/systemtray/clock)"

echo "==> [Plasma Milestone 1] Validating the installed org.arcos.shell package structure"
NEW_SHELL="$AIR/usr/share/plasma/shells/org.arcos.shell"
[ "$(python3 -c "import json;print(json.load(open('$NEW_SHELL/metadata.json'))['KPlugin']['Id'])")" = "org.arcos.shell" ] \
  || { echo "ERROR: metadata.json Id does not match the directory name org.arcos.shell."; exit 1; }
for f in metadata.json; do
  [ -f "$NEW_SHELL/$f" ] || { echo "ERROR: $NEW_SHELL/$f missing after copy."; exit 1; }
done
echo "    org.arcos.shell installed at /usr/share/plasma/shells/org.arcos.shell (copy of the real default shell, Id renamed)"
if command -v kpackagetool6 >/dev/null 2>&1; then
  kpackagetool6 --type Plasma/Shell --show org.arcos.shell 2>&1 | sed 's/^/    kpackagetool6: /' || true
fi

echo "==> [Plasma Milestone 1] Installing the ArcOS color schemes"
install -Dm644 "$HERE/color-schemes/ArcOSDark.colors"  "$AIR/usr/share/color-schemes/ArcOSDark.colors"
install -Dm644 "$HERE/color-schemes/ArcOSLight.colors" "$AIR/usr/share/color-schemes/ArcOSLight.colors"

echo "==> [Plasma Milestone 1] Adding the ArcOS-on-Plasma session"
# No separate stock-Plasma recovery session: that direction was dropped (see
# RECOVERY-ARCHITECTURE.md). Hyprland remains the only fallback.
install -Dm644 "$HERE/session/arcos-sonora-plasma.desktop" "$AIR/usr/share/wayland-sessions/arcos-sonora-plasma.desktop"
install -Dm755 "$HERE/session/arcos-session-plasma"        "$AIR/usr/local/bin/arcos-session-plasma"
install -Dm755 "$HERE/session/arcos-switch-session"        "$AIR/usr/local/bin/arcos-switch-session"
install -Dm755 "$HERE/session/arcos-plasmashell-wrapper"   "$AIR/usr/local/bin/arcos-plasmashell-wrapper"
# The ArcShell systemd-unit override is now seeded directly into skel (present from
# liveuser's first login on every boot) instead of being copied in at runtime by
# arcos-switch-session -- see plasma-plasmashell-arcshell.conf's own header for why this
# changed after Test #3. Harmless under Hyprland, since nothing there ever starts
# plasma-plasmashell.service.
install -Dm644 "$HERE/session/plasma-plasmashell-arcshell.conf" \
  "$SKEL/.config/systemd/user/plasma-plasmashell.service.d/arcos-shell.conf"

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
