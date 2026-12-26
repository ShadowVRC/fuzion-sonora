#!/usr/bin/env python3
"""make_theme.py VIDEO THEME_DIR - turns boot.mp4 into the Plymouth boot theme (1080p, 60 fps).

Each frame is cut down to the part that is not black, so it stays full quality and small.
Only the few large "sweep" frames are stored at half size.
"""
import glob
import hashlib
import os
import subprocess
import sys
import tempfile

from PIL import Image

video, theme = sys.argv[1], sys.argv[2]
SECONDS = 4.0          # the animation has settled on the final title by then
rows, seen = [], {}
with tempfile.TemporaryDirectory() as tmp:
    subprocess.run(["ffmpeg", "-v", "error", "-i", video, "-t", str(SECONDS), "-vf",
                    "fps=60,scale=1920:1080:flags=lanczos", os.path.join(tmp, "%04d.png")], check=True)
    for path in sorted(glob.glob(os.path.join(tmp, "*.png"))):
        img = Image.open(path).convert("RGB")
        box = img.convert("L").point(lambda p: 255 if p > 6 else 0).getbbox() or (958, 538, 962, 542)
        half = (box[2] - box[0]) * (box[3] - box[1]) > 1920 * 1080 // 4
        if half:
            x, y, part = 0, 0, img.resize((960, 540), Image.LANCZOS)
        else:
            x, y, part = box[0], box[1], img.crop(box)
        key = hashlib.sha1(part.tobytes() + str(part.size).encode()).hexdigest()
        if key not in seen:
            seen[key] = "frame-%d.png" % len(seen)
            part.save(os.path.join(theme, seen[key]))
        rows.append((seen[key], x, y, 2 if half else 1))

script = ["FRAMES = %d;" % len(rows)]
for i, (name, x, y, zoom) in enumerate(rows):
    script.append('F[%d] = "%s"; X[%d] = %d; Y[%d] = %d; Z[%d] = %d;' % (i, name, i, x, i, y, i, zoom))
script.append("""
Window.SetBackgroundTopColor(0, 0, 0);
Window.SetBackgroundBottomColor(0, 0, 0);

# Never drawn larger than 1080p; smaller screens scale it down
scale = Math.Min(1, Math.Min(Window.GetWidth() / 1920, Window.GetHeight() / 1080));
left = Window.GetX() + Math.Int((Window.GetWidth() - 1920 * scale) / 2);
top = Window.GetY() + Math.Int((Window.GetHeight() - 1080 * scale) / 2);
sprite = Sprite();
shown = "";

fun show(i) {
    if (F[i] == shown) return;
    shown = F[i];
    img = Image(F[i]);      # one frame in memory at a time
    k = scale * Z[i];
    if (k != 1) img = img.Scale(Math.Int(img.GetWidth() * k), Math.Int(img.GetHeight() * k));
    sprite.SetImage(img);
    sprite.SetPosition(left + Math.Int(X[i] * scale), top + Math.Int(Y[i] * scale), 0);
}

tick = 0;
fun refresh() {
    tick++;
    i = tick - 30;          # hold the logo for half a second
    if (i < 0) i = 0;
    if (i > FRAMES - 1) i = FRAMES - 1;
    show(i);
}

show(0);
Plymouth.SetRefreshRate(60);
Plymouth.SetRefreshFunction(refresh);
""")
with open(os.path.join(theme, "fuzion.script"), "w", encoding="utf-8") as f:
    f.write("\n".join(script))
print("    %d frames at 60 fps, %d unique images" % (len(rows), len(seen)))
