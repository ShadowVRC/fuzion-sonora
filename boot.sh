#!/usr/bin/env bash
# boot.sh - Plymouth boot screen: seamless Fuzion "F" logo -> smooth boot animation.
# Optimized for smooth playback even without GPU acceleration (VirtualBox / software fb).
# Sourced by desktop.sh. Uses HERE, PROFILE, AIR.
echo "==> Boot screen: seamless logo and smooth CPU-friendly animation"
command -v ffmpeg >/dev/null 2>&1 || pacman -S --noconfirm --needed ffmpeg
THEME="$AIR/usr/share/plymouth/themes/fuzion"
mkdir -p "$THEME" "$AIR/etc/plymouth"

install -m644 "$HERE/boot/logo.png" "$THEME/logo.png"
# 640x360 @ 15fps (~67 small PNGs) plays smoothly on pure CPU without stuttering.
# logo.png is pre-rendered on the exact same 640x360 pure-black canvas with the F at 10.0% height
# (matching frame 0 of boot.mp4) so the handoff from logo -> animation is pixel-seamless.
ffmpeg -v error -i "$HERE/boot/boot.mp4" -t 4.5 -vf "fps=15,scale=640:360:flags=lanczos" -compression_level 3 "$THEME/frame-%d.png"
FRAMES=$(ls "$THEME"/frame-*.png | wc -l)
echo "    $FRAMES frames (640x360 @ 15fps), $(du -sh "$THEME" | cut -f1)"

cat > "$THEME/fuzion.plymouth" <<'EOF'
[Plymouth Theme]
Name=Fuzion
Description=Fuzion ArcOS boot
ModuleName=script

[script]
ImageDir=/usr/share/plymouth/themes/fuzion
ScriptFile=/usr/share/plymouth/themes/fuzion/fuzion.script
EOF

{ echo "FRAMES = $FRAMES;"; cat <<'EOF'; } > "$THEME/fuzion.script"
Window.SetBackgroundTopColor(0, 0, 0);
Window.SetBackgroundBottomColor(0, 0, 0);

win_w = Window.GetWidth();
win_h = Window.GetHeight();

# Compute one constant scale factor to fit 640x360 cleanly inside the display
scale = Math.Min(win_w / 640, win_h / 360);
draw_w = Math.Int(640 * scale);
draw_h = Math.Int(360 * scale);
draw_x = Window.GetX() + Math.Int((win_w - draw_w) / 2);
draw_y = Window.GetY() + Math.Int((win_h - draw_h) / 2);

sprite = Sprite();
sprite.SetX(draw_x);
sprite.SetY(draw_y);

# Scale only the currently displayed image. Caching every frame at the display's native
# resolution can consume multiple gigabytes on 4K hardware.
logo = Image("logo.png");
if (draw_w != 640 || draw_h != 360) {
    logo = logo.Scale(draw_w, draw_h);
}
sprite.SetImage(logo);

# Cache decoded source frames at 640x360; scale the selected frame only when displayed.
# This keeps memory bounded regardless of the monitor's resolution.
cache = [];
for (idx = 1; idx <= FRAMES; idx++) {
    cache[idx] = Image("frame-" + idx + ".png");
}

tick = 0;
shown = 0;

# Plymouth refresh runs at ~50Hz:
#  - Hold seamless logo for ~1.0s (50 ticks)
#  - Advance 15fps animation smoothly (every 3 ticks ~= 16.6fps)
#  - Hold final "Fuzion ArcOS" frame cleanly until desktop takes over
fun refresh() {
    tick++;
    if (tick < 50) return;
    i = Math.Int((tick - 50) / 3) + 1;
    if (i > FRAMES) i = FRAMES;
    if (i == shown) return;
    shown = i;
    img = cache[i];
    if (draw_w != 640 || draw_h != 360) {
        img = img.Scale(draw_w, draw_h);
    }
    sprite.SetImage(img);
}
Plymouth.SetRefreshFunction(refresh);
EOF

printf '[Daemon]\nTheme=fuzion\nShowDelay=0\n' > "$AIR/etc/plymouth/plymouthd.conf"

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
