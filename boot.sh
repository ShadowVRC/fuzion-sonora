#!/usr/bin/env bash
# boot.sh - Plymouth boot screen: the Fuzion "F", then the boot animation.
# Sourced by desktop.sh. Uses HERE, PROFILE, AIR.
echo "==> Boot screen: logo and animation"
command -v ffmpeg >/dev/null 2>&1 || pacman -S --noconfirm --needed ffmpeg
THEME="$AIR/usr/share/plymouth/themes/fuzion"
mkdir -p "$THEME" "$AIR/etc/plymouth" "$AIR/etc/systemd/system/plymouth-quit.service.d"
install -m644 "$HERE/boot/logo.png" "$THEME/logo.png"
ffmpeg -v error -i "$HERE/boot/boot.mp4" -t 4.5 -vf "fps=25,scale=960:540" "$THEME/frame-%d.png"
FRAMES=$(ls "$THEME"/frame-*.png | wc -l)
echo "    $FRAMES frames, $(du -sh "$THEME" | cut -f1)"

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
sprite = Sprite();
tick = 0;
shown = 0;

fun show(image) {
    sprite.SetImage(image);
    sprite.SetX(Window.GetX() + (Window.GetWidth() - image.GetWidth()) / 2);
    sprite.SetY(Window.GetY() + (Window.GetHeight() - image.GetHeight()) / 2);
}

size = Math.Int(Window.GetHeight() * 0.22);
show(Image("logo.png").Scale(size, size));

# about 50 ticks a second: logo for 1.5 s, then 25 frames a second, then hold the last frame
fun refresh() {
    tick++;
    if (tick < 75) return;
    i = Math.Int((tick - 75) / 2) + 1;
    if (i > FRAMES) i = FRAMES;
    if (i == shown) return;
    shown = i;
    frame = Image("frame-" + i + ".png");
    scale = Math.Min(Window.GetWidth() / frame.GetWidth(), Window.GetHeight() / frame.GetHeight());
    show(frame.Scale(Math.Int(frame.GetWidth() * scale), Math.Int(frame.GetHeight() * scale)));
}
Plymouth.SetRefreshFunction(refresh);
EOF

printf '[Daemon]\nTheme=fuzion\nShowDelay=0\n' > "$AIR/etc/plymouth/plymouthd.conf"
# Give the animation time to finish before the desktop takes over the screen
printf '[Service]\nExecStartPre=/usr/bin/sleep 4\n' > "$AIR/etc/systemd/system/plymouth-quit.service.d/fuzion.conf"

HOOKS="$AIR/etc/mkinitcpio.conf.d/archiso.conf"
sed -i -E '/^HOOKS=/ s/\b(udev|systemd)\b/\1 plymouth/' "$HOOKS"
grep -q '^HOOKS=.*plymouth' "$HOOKS" || { echo "ERROR: could not add the plymouth hook to $HOOKS"; exit 1; }

n=0
while IFS= read -r f; do
  sed -i '/archisobasedir=/ s/$/ quiet splash/' "$f"; n=$((n+1))
done < <(grep -rl 'archisobasedir=' "$PROFILE/efiboot" "$PROFILE/syslinux" "$PROFILE/grub" 2>/dev/null)
[ "$n" -gt 0 ] || { echo "ERROR: no boot entries found to add 'splash' to."; exit 1; }
echo "    splash enabled in $n boot file(s)"
