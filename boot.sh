#!/usr/bin/env bash
# boot.sh - Plymouth boot screen: seamless Fuzion "F" logo -> smooth boot animation.
# Optimized for smooth playback even without GPU acceleration (VirtualBox / software fb).
# Sourced by desktop.sh. Uses HERE, PROFILE, AIR.
echo "==> Boot screen: seamless logo and smooth CPU-friendly animation"
command -v ffmpeg >/dev/null 2>&1 || pacman -S --noconfirm --needed ffmpeg
python3 -c 'import PIL' 2>/dev/null || pacman -S --noconfirm --needed python-pillow
THEME="$AIR/usr/share/plymouth/themes/fuzion"
mkdir -p "$THEME" "$AIR/etc/plymouth"
python3 "$HERE/boot/make_theme.py" "$HERE/boot/boot.mp4" "$THEME"
echo "    theme size: $(du -sh "$THEME" | cut -f1)"

cat > "$THEME/fuzion.plymouth" <<'EOF'
[Plymouth Theme]
Name=Fuzion
Description=Fuzion ArcOS boot
ModuleName=script

[script]
ImageDir=/usr/share/plymouth/themes/fuzion
ScriptFile=/usr/share/plymouth/themes/fuzion/fuzion.script
EOF

printf '[Daemon]\nTheme=fuzion\nShowDelay=0\n' > "$AIR/etc/plymouth/plymouthd.conf"

# Keep the boot screen up until the animation has finished, then fade it out (see boot/arcos-boot-wait)
install -Dm755 "$HERE/boot/arcos-boot-wait" "$AIR/usr/local/bin/arcos-boot-wait"
install -Dm644 "$HERE/boot/plymouth-quit.conf" "$AIR/etc/systemd/system/plymouth-quit.service.d/zz-arcos-wait.conf"
install -Dm644 "$HERE/boot/sddm-after-plymouth.conf" "$AIR/etc/systemd/system/sddm.service.d/arcos-boot.conf"
echo 'file_permissions+=(["/usr/local/bin/arcos-boot-wait"]="0:0:755")' >> "$PROFILE/profiledef.sh"

HOOKS="$AIR/etc/mkinitcpio.conf.d/archiso.conf"
python3 - "$HOOKS" <<'PY'
import re
import sys

path = sys.argv[1]
with open(path, encoding="utf-8") as f:
    text = f.read()

match = re.search(r"(?m)^(\s*HOOKS=\()(.*?)(\)\s*(?:#.*)?)$", text)
if not match:
    raise SystemExit(f"ERROR: no HOOKS array found in {path}")

hooks = match.group(2).split()
if "plymouth" not in hooks:
    anchor = "kms" if "kms" in hooks else "udev" if "udev" in hooks else "systemd" if "systemd" in hooks else None
    if anchor is None:
        raise SystemExit(f"ERROR: no udev/systemd hook found in {path}")
    hooks.insert(hooks.index(anchor) + 1, "plymouth")
    text = text[:match.start()] + match.group(1) + " ".join(hooks) + match.group(3) + text[match.end():]
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)
PY
grep -q '^HOOKS=.*plymouth' "$HOOKS" || { echo "ERROR: could not add the plymouth hook to $HOOKS"; exit 1; }

n=0
while IFS= read -r f; do
  sed -i '/archisobasedir=/ s/$/ quiet splash/' "$f"; n=$((n+1))
done < <(grep -rl 'archisobasedir=' "$PROFILE/efiboot" "$PROFILE/syslinux" "$PROFILE/grub" 2>/dev/null)
[ "$n" -gt 0 ] || { echo "ERROR: no boot entries found to add 'splash' to."; exit 1; }
echo "    splash enabled in $n boot file(s)"

# A second boot choice for real PCs that show a black screen (mostly graphics cards):
# no boot animation, basic graphics, and messages on screen. Also rename Arch's menu titles.
echo "==> Adding the safe graphics boot choice"
python3 - "$PROFILE" <<'PY'
import glob, re, sys
profile = sys.argv[1]
def safe(options):
    return re.sub(r" (quiet|splash)\b", "", options) + " nomodeset plymouth.enable=0"

src = profile + "/efiboot/loader/entries/01-archiso-linux.conf"
text = open(src).read()
text = re.sub(r"(?m)^title .*", "title    ArcOS Sonora", text)
open(src, "w").write(text)
other = re.sub(r"(?m)^title .*", "title    ArcOS Sonora (safe graphics)", text)
other = re.sub(r"(?m)^sort-key .*", "sort-key 01a", other)
other = re.sub(r"(?m)^options .*", lambda m: safe(m.group(0)), other)
open(profile + "/efiboot/loader/entries/01a-arcos-safe.conf", "w").write(other)

# Normal graphics without the boot animation: shows whether the animation or the graphics driver hangs
def plain(options):
    return re.sub(r" (quiet|splash)\b", "", options) + " plymouth.enable=0"
third = re.sub(r"(?m)^title .*", "title    ArcOS Sonora (no animation)", text)
third = re.sub(r"(?m)^sort-key .*", "sort-key 01b", third)
third = re.sub(r"(?m)^options .*", lambda m: plain(m.group(0)), third)
open(profile + "/efiboot/loader/entries/01b-arcos-noanim.conf", "w").write(third)

path = profile + "/syslinux/archiso_sys-linux.cfg"
text = open(path).read()
block = re.search(r"(?ms)^LABEL arch\n.*?^APPEND [^\n]*\n", text)
if not block:
    raise SystemExit("ERROR: BIOS boot entry not found")
main = re.sub(r"MENU LABEL .*", "MENU LABEL ArcOS Sonora", block.group(0))
main = re.sub(r"(?s)TEXT HELP.*?ENDTEXT\n", "", main)
extra = main.replace("LABEL arch\n", "LABEL arcsafe\n").replace("MENU LABEL ArcOS Sonora", "MENU LABEL ArcOS Sonora (safe graphics)")
extra = re.sub(r"(?m)^APPEND .*", lambda m: safe(m.group(0)), extra)
third = main.replace("LABEL arch\n", "LABEL arcplain\n").replace("MENU LABEL ArcOS Sonora", "MENU LABEL ArcOS Sonora (no animation)")
third = re.sub(r"(?m)^APPEND .*", lambda m: plain(m.group(0)), third)
open(path, "w").write(text[:block.start()] + main + "\n" + extra + "\n" + third + text[block.end():])

for f in glob.glob(profile + "/syslinux/*.cfg") + glob.glob(profile + "/efiboot/loader/entries/*.conf"):
    t = open(f).read()
    if "Arch Linux install medium" in t:
        open(f, "w").write(t.replace("Arch Linux install medium", "ArcOS Sonora"))

# Real PCs:
# copytoram=n runs from the USB stick instead of first copying everything into memory.
# nouveau (open NVIDIA driver) froze a two-graphics laptop at the desktop handover, so it is
# not loaded; the Intel/AMD chip drives the screen. NVIDIA-only PCs get basic graphics.
def tune(match):
    line = match.group(0) + " copytoram=n"
    if "nomodeset" not in line:
        line += " modprobe.blacklist=nouveau"
    return line
for f in glob.glob(profile + "/efiboot/loader/entries/*.conf"):
    t = open(f).read()
    open(f, "w").write(re.sub(r"(?m)^options .*archisobasedir.*", tune, t))
for f in glob.glob(profile + "/syslinux/*.cfg"):
    t = open(f).read()
    open(f, "w").write(re.sub(r"(?m)^APPEND .*archisobasedir.*", tune, t))

for head in glob.glob(profile + "/syslinux/archiso_head.cfg"):
    t = open(head).read()
    t = re.sub(r"(?m)^MENU TITLE .*", "MENU TITLE ArcOS Sonora", t)
    t = re.sub(r"(?m)^MENU BACKGROUND .*\n", "", t)
    open(head, "w").write(t)
PY
