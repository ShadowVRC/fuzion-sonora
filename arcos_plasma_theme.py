#!/usr/bin/env python3
"""Writes the "arcos" Plasma desktop theme: rounded, frosted dock and popups.

   python3 arcos_plasma_theme.py OUTPUT_DIR

Anything not drawn here comes from Plasma's default theme. Colours follow the system colour scheme.
"""
import json
import os
import sys

# folder -> how solid the background is ("translucent" is used while blur is available)
VARIANTS = {"translucent": 0.58, "": 0.88, "opaque": 1.0}
SHAPES = {"widgets/panel-background.svg": (28, 8, 12), "dialogs/background.svg": (26, 10, 10)}


def frame(prefix, ox, radius, alpha, border):
    """The nine pieces of one Plasma FrameSvg. alpha None draws the blur mask."""
    r, mid = radius, 32
    cls = 'fill="#000"' if alpha is None else 'class="ColorScheme-Background" fill="currentColor" fill-opacity="%s"' % alpha
    pos = (0, r, r + mid)
    size = (r, mid, r)
    corners = {"topleft": f"M0 {r}A{r} {r} 0 0 1 {r} 0V{r}Z", "topright": f"M0 0A{r} {r} 0 0 1 {r} {r}H0Z",
               "bottomright": f"M{r} 0A{r} {r} 0 0 1 0 {r}V0Z", "bottomleft": f"M{r} {r}A{r} {r} 0 0 1 0 0H{r}Z"}
    out = []
    for row, vert in enumerate(("top", "", "bottom")):
        for col, horiz in enumerate(("left", "", "right")):
            name = vert + horiz or "center"
            w, h, x, y = size[col], size[row], ox + pos[col], pos[row]
            line = None
            if name in corners:
                path = corners[name]
                # 1px rim along the arc, as a filled ring (a stroke would grow the piece and leave seams)
                q = r - 1
                line = {"topleft": f"M0 {r}A{r} {r} 0 0 1 {r} 0V1A{q} {q} 0 0 0 1 {r}Z",
                        "topright": f"M0 0A{r} {r} 0 0 1 {r} {r}H{q}A{q} {q} 0 0 0 0 1Z",
                        "bottomright": f"M{r} 0A{r} {r} 0 0 1 0 {r}V{q}A{q} {q} 0 0 0 {q} 0Z",
                        "bottomleft": f"M{r} {r}A{r} {r} 0 0 1 0 0H1A{q} {q} 0 0 0 {r} {q}Z"}[name]
            else:
                path = f"M0 0H{w}V{h}H0Z"
                line = {"top": f"M0 0H{w}V1H0Z", "bottom": f"M0 {h - 1}H{w}V{h}H0Z",
                        "left": f"M0 0H1V{h}H0Z", "right": f"M{w - 1} 0H{w}V{h}H{w - 1}Z"}.get(name)
            shape = f'<path d="{path}" {cls}/>'
            if border and line:
                shape += f'<path d="{line}" class="ColorScheme-Text" fill="currentColor" fill-opacity=".16"/>'
            out.append(f'<g id="{prefix}{name}" transform="translate({x} {y})">{shape}</g>')
    return "".join(out)


def build(radius, top, side, alpha):
    body = frame("", 0, radius, alpha, True) + frame("mask-", 200, radius, None, False)
    for name, w, h in (("top", 4, top), ("bottom", 4, top), ("left", side, 4), ("right", side, 4)):
        body += f'<rect id="hint-{name}-margin" x="400" y="0" width="{w}" height="{h}" fill="none"/>'
    body += '<rect id="hint-stretch-borders" x="420" y="0" width="1" height="1" fill="none"/>'
    return ('<svg xmlns="http://www.w3.org/2000/svg" width="440" height="100">'
            '<style type="text/css" id="current-color-scheme">'
            '.ColorScheme-Background{color:#f4f3f1}.ColorScheme-Text{color:#25242a}</style>' + body + '</svg>\n')


def main(out):
    for variant, alpha in VARIANTS.items():
        for rel, (radius, top, side) in SHAPES.items():
            path = os.path.join(out, variant, rel)
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, "w", encoding="utf-8") as f:
                f.write(build(radius, top, side, alpha))
    with open(os.path.join(out, "metadata.json"), "w", encoding="utf-8") as f:
        json.dump({"KPlugin": {"Id": "arcos", "Name": "ArcOS Sonora", "License": "GPL-2.0-or-later",
                               "Authors": [{"Name": "Fuzion"}], "Version": "1.0"},
                   "X-Plasma-API-Minimum-Version": "6.0"}, f, indent=1)
    with open(os.path.join(out, "plasmarc"), "w", encoding="utf-8") as f:
        f.write("[BlurBehindEffect]\nenabled=true\n\n[AdaptiveTransparency]\nenabled=true\n\n"
                "[ContrastEffect]\nenabled=true\ncontrast=0.25\nintensity=1.6\nsaturation=1.8\n")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit("Usage: python3 arcos_plasma_theme.py OUTPUT_DIR")
    main(sys.argv[1])
