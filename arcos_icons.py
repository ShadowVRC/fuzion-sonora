#!/usr/bin/env python3
"""Builds the "ArcOS Sonora" icon theme (SVG, drawn in the ArcOS pastel-gradient style).

   python3 arcos_icons.py OUTPUT_DIR      writes OUTPUT_DIR/index.theme and the icons

Only the icons ArcOS redesigns are in the theme. Everything else falls back to Papirus.
The SVGs use plain shapes and gradients only, so they render the same in Qt and GTK.
"""
import math
import os
import sys

# ---------------------------------------------------------------- building blocks
def squircle(gid, c1, c2, c3=None):
    """Rounded tile with a gradient, a soft lower edge and a glassy top highlight."""
    stops = '<stop offset="0" stop-color="%s"/>' % c1
    if c3:
        stops += '<stop offset="0.55" stop-color="%s"/><stop offset="1" stop-color="%s"/>' % (c2, c3)
    else:
        stops += '<stop offset="1" stop-color="%s"/>' % c2
    defs = ('<linearGradient id="%s" x1="0.1" y1="0" x2="0.9" y2="1">%s</linearGradient>'
            '<linearGradient id="%s-hi" x1="0" y1="0" x2="0" y2="1">'
            '<stop offset="0" stop-color="#ffffff" stop-opacity="0.38"/>'
            '<stop offset="1" stop-color="#ffffff" stop-opacity="0"/></linearGradient>' % (gid, stops, gid))
    body = ('<rect x="8" y="11" width="112" height="112" rx="29" fill="#1b1d3a" opacity="0.18"/>'
            '<rect x="8" y="8" width="112" height="112" rx="29" fill="url(#%s)"/>'
            '<rect x="8" y="8" width="112" height="56" rx="29" fill="url(#%s-hi)"/>'
            '<rect x="8.5" y="8.5" width="111" height="111" rx="28.5" fill="none" stroke="#ffffff" '
            'stroke-opacity="0.35"/>' % (gid, gid))
    return defs, body


def svg(defs, body):
    return ('<?xml version="1.0" encoding="UTF-8"?>\n'
            '<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 128 128">'
            '<defs>%s</defs>%s</svg>\n' % (defs, body))


# ---------------------------------------------------------------- app icons
def icon_arcos():
    d, b = squircle("a", "#3fd0ff", "#2f7dff", "#7b3df5")
    arc = ('<path d="M27 86 Q64 18 101 86" fill="none" stroke="#ffffff" stroke-width="9" stroke-linecap="round"/>'
           '<path d="M50 92 Q76 66 102 90" fill="none" stroke="#ffffff" stroke-opacity="0.45" '
           'stroke-width="4.5" stroke-linecap="round"/>')
    return svg(d, b + arc)


def icon_gear():
    d, b = squircle("g", "#a29fbe", "#6c6889", "#4c4868")
    pts = []
    for i in range(8):
        a = math.radians(i * 45)
        for da, r in ((-17, 28), (-10, 37), (10, 37), (17, 28)):
            t = a + math.radians(da)
            pts.append((64 + r * math.sin(t), 64 - r * math.cos(t)))
    path = "M" + " L".join("%.1f %.1f" % p for p in pts) + " Z"
    hole = "M64 52 a12 12 0 1 0 0.01 0 Z"
    gear = '<path d="%s %s" fill="#f4f3ff" fill-rule="evenodd" fill-opacity="0.95"/>' % (path, hole)
    ring = '<circle cx="64" cy="64" r="6" fill="#6c6889"/>'
    return svg(d, b + gear + ring)


def icon_terminal():
    d, b = squircle("t", "#383a4d", "#20212d", "#12131a")
    g = ('<path d="M36 48 L58 64 L36 80" fill="none" stroke="#ffffff" stroke-width="8" '
         'stroke-linecap="round" stroke-linejoin="round"/>'
         '<path d="M68 82 H92" fill="none" stroke="#ffffff" stroke-width="8" stroke-linecap="round"/>')
    return svg(d, b + g)


def icon_trash(full=False):
    d, b = squircle("r", "#f6f4ff", "#dcd9f4", "#bdb9e6")
    c = "#6f6a95"
    g = ('<path d="M42 50 H86 L82 98 Q81.5 104 76 104 H52 Q46.5 104 46 98 Z" fill="%s" fill-opacity="0.9"/>'
         '<rect x="38" y="42" width="52" height="7" rx="3.5" fill="%s"/>'
         '<rect x="54" y="35" width="20" height="8" rx="4" fill="%s"/>'
         '<path d="M56 58 V94 M64 58 V94 M72 58 V94" stroke="#ffffff" stroke-opacity="0.55" '
         'stroke-width="3.2" stroke-linecap="round"/>' % (c, c, c))
    if full:
        g += '<path d="M48 46 L56 36 L66 44 L76 34 L82 44" fill="none" stroke="%s" stroke-width="3" ' \
             'stroke-linecap="round" stroke-linejoin="round" opacity="0.8"/>' % c
    return svg(d, b + g)


def icon_globe():
    d, b = squircle("w", "#4ad6ff", "#2c86ff", "#3f5cf0")
    s = 'fill="none" stroke="#ffffff" stroke-width="5" stroke-linecap="round"'
    g = ('<circle cx="64" cy="64" r="34" %s/><ellipse cx="64" cy="64" rx="15" ry="34" %s/>'
         '<path d="M30 64 H98 M36 46 H92 M36 82 H92" %s/>' % (s, s, s))
    return svg(d, b + g)


def icon_monitor():
    d, b = squircle("m", "#1f3550", "#17283f", "#0e1a2b")
    g = ('<path d="M32 66 H48 L56 48 L66 84 L74 60 L80 66 H96" fill="none" stroke="#48e0b0" '
         'stroke-width="6" stroke-linecap="round" stroke-linejoin="round"/>')
    return svg(d, b + g)


def icon_calculator():
    d, b = squircle("c", "#4d4a66", "#32304a", "#1f1d33")
    keys = ""
    for r in range(3):
        for c in range(3):
            col = "#ff9f43" if c == 2 else "#d8d6ee"
            keys += '<rect x="%d" y="%d" width="14" height="11" rx="4" fill="%s"/>' % (35 + c * 19, 62 + r * 16, col)
    g = '<rect x="34" y="30" width="60" height="22" rx="6" fill="#9fe6d0" fill-opacity="0.9"/>' + keys
    return svg(d, b + g)


# ---------------------------------------------------------------- folders
def folder(gid, glyph=""):
    defs = ('<linearGradient id="%sb" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ff8f6b"/>'
            '<stop offset="1" stop-color="#e8505b"/></linearGradient>'
            '<linearGradient id="%sf" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="#ffb199"/>'
            '<stop offset="1" stop-color="#f26a6a"/></linearGradient>' % (gid, gid))
    body = ('<path d="M12 40 Q12 28 24 28 H50 L60 38 H104 Q116 38 116 50 V100 Q116 110 106 110 H22 Q12 110 12 100 Z" '
            'fill="#1b1d3a" opacity="0.16" transform="translate(0 3)"/>'
            '<path d="M12 38 Q12 26 24 26 H50 L60 36 H104 Q116 36 116 48 V98 Q116 108 106 108 H22 Q12 108 12 98 Z" '
            'fill="url(#%sb)"/>'
            '<rect x="12" y="46" width="104" height="62" rx="11" fill="url(#%sf)"/>'
            '<rect x="12.5" y="46.5" width="103" height="61" rx="10.5" fill="none" stroke="#ffffff" '
            'stroke-opacity="0.45"/>' % (gid, gid))
    return svg(defs, body + glyph)


GLYPH = 'fill="none" stroke="#8f2035" stroke-opacity="0.9" stroke-width="6" stroke-linecap="round" stroke-linejoin="round"'


def folder_glyphs():
    return {
        "folder": "",
        "folder-download": '<path d="M64 60 V88 M52 78 L64 90 L76 78 M50 98 H78" %s/>' % GLYPH,
        "folder-documents": '<path d="M50 58 H70 L80 68 V98 H50 Z M70 58 V68 H80 M56 80 H74 M56 88 H74" %s/>' % GLYPH,
        "folder-music": '<path d="M76 60 V88 M76 60 L58 66 V92 M58 92 a6 5 0 1 1 -0.1 0 M76 88 a6 5 0 1 1 -0.1 0" %s/>' % GLYPH,
        "folder-pictures": '<rect x="46" y="58" width="36" height="34" rx="5" %s/><path d="M48 88 L60 76 L68 84 L74 78 L82 88" %s/>' % (GLYPH, GLYPH),
        "folder-videos": '<rect x="48" y="58" width="32" height="36" rx="5" %s/><path d="M48 70 H80 M48 82 H80 M58 58 V94 M70 58 V94" %s/>' % (GLYPH, GLYPH),
        "user-home": '<path d="M44 78 L64 58 L84 78 M50 74 V96 H78 V74 M60 96 V84 H68 V96" %s/>' % GLYPH,
        "user-desktop": '<rect x="44" y="58" width="40" height="28" rx="5" %s/><path d="M56 96 H72 M64 86 V96" %s/>' % (GLYPH, GLYPH),
    }


# ---------------------------------------------------------------- arc logo for the menu bar
def logo_line(color):
    return ('<?xml version="1.0" encoding="UTF-8"?>\n'
            '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24">'
            '<path d="M3.2 17.6 Q12 1.2 20.8 17.6" fill="none" stroke="%s" stroke-width="2.6" stroke-linecap="round"/>'
            '<path d="M9 18.6 Q13.6 13 20.2 18.2" fill="none" stroke="%s" stroke-opacity="0.55" stroke-width="1.6" '
            'stroke-linecap="round"/></svg>\n' % (color, color))


# ---------------------------------------------------------------- the ArcOS icon sheet
W = "#ffffff"
def F(d, c=W, o=1):   # filled shape
    return '<path d="%s" fill="%s" fill-opacity="%s"/>' % (d, c, o)
def S(d, c=W, w=8):   # rounded stroke
    return ('<path d="%s" fill="none" stroke="%s" stroke-width="%s" stroke-linecap="round" '
            'stroke-linejoin="round"/>' % (d, c, w))
def C(x, y, r, c=W):
    return '<circle cx="%s" cy="%s" r="%s" fill="%s"/>' % (x, y, r, c)
def R(x, y, w, h, r, c=W, o=1):
    return '<rect x="%s" y="%s" width="%s" height="%s" rx="%s" fill="%s" fill-opacity="%s"/>' % (x, y, w, h, r, c, o)

FOLDER = F("M30 44q0-6 6-6h18l8 8h30q6 0 6 6v36q0 6-6 6H36q-6 0-6-6z", W, .8) + R(30, 54, 68, 40, 7)

SHEET = {   # name: (top colour, bottom colour, glyph)
    "files": ("#ff8a5c", "#ee3650", FOLDER),
    "browser": ("#2f8bff", "#3b2fc4", S("M64 30a34 34 0 1 0 .1 0M30 64h68M64 30c-22 18-22 50 0 68M64 30c22 18 22 50 0 68", W, 5.5)),
    "settings": ("#5b5878", "#2f2d45", "GEAR"),
    "store": ("#f02fb0", "#ff7a3d", R(36, 48, 56, 50, 10) + S("M50 54V44a14 14 0 0 1 28 0v10", W, 7)),
    "terminal": ("#474a60", "#1c1d29", S("M38 44l22 20-22 20") + S("M68 86h24", "#ff6b6b")),
    "calculator": ("#4c5578", "#282a3a", S("M36 46h20M46 36v20M74 46h20M36 82h20M46 72v20") + R(70, 72, 28, 24, 7, "#72d641") + S("M77 80h14M77 89h14", W, 5)),
    "gallery": ("#ff2f8e", "#9a1ea8", "".join(C(x, y, 14) for x, y in ((64, 41), (86, 57), (77, 83), (51, 83), (42, 57))) + C(64, 64, 9, "#d9218f")),
    "music": ("#4f7df3", "#2c2fa8", S("M56 86V42l34-8v44", W, 7) + C(47, 87, 11) + C(81, 79, 11)),
    "calendar": ("#ffffff", "#e3dcea", R(8, 8, 112, 36, 18, "#1673ff") + S("M44 20v8M84 20v8", W, 7) + '<text x="64" y="98" font-family="Inter,sans-serif" font-size="52" font-weight="700" text-anchor="middle" fill="#2b2f4a">31</text>'),
    "resources": ("#3be3a0", "#0f9d78", S("M30 68h16l12-28 14 46 10-22 6 10h12", W, 7)),
    "notes": ("#ffab33", "#f5512f", F("M40 30h34l18 18v46q0 6-6 6H40q-6 0-6-6V36q0-6 6-6z") + S("M46 62h34M46 74h34M46 86h20", "#f87d30", 6)),
    "mail": ("#2a95ff", "#1a44d8", R(28, 40, 72, 50, 9) + S("M34 46l30 24 30-24", "#1f66ea", 6)),
    "weather": ("#19a5ff", "#0a62e8", C(62, 52, 20, "#ffc93c") + F("M52 94a15 15 0 0 1 0-30 21 21 0 0 1 39 2 14 14 0 0 1-3 28z")),
    "maps": ("#ffffff", "#e3dcea", F("M64 28a27 27 0 0 1 27 27c0 20-27 46-27 46S37 75 37 55a27 27 0 0 1 27-27z", "#f26b5b") + C(64, 55, 11)),
    "video": ("#a53cff", "#4a19b8", F("M49 39l42 25-42 25z")),
    "camera": ("#ffffff", "#dcd6e4", C(64, 66, 36, "#2b2d3e") + C(64, 66, 22, "#151626") + C(64, 66, 10, "#3b3f8f") + C(98, 30, 8, "#f5364a")),
    "clock": ("#4a63a8", "#1d2750", C(64, 64, 40, "#152040") + S("M64 64V36M64 64l22-14", "#ff8a5c", 6) + C(64, 64, 6)),
    "contacts": ("#1fd0c2", "#0a7f95", C(64, 46, 17) + F("M32 96c0-42 64-42 64 0z")),
    "phone": ("#45de85", "#14955c", F("M42 30l14 2 8 20-10 8c6 12 14 20 26 26l8-10 20 8 2 14c-4 10-14 12-24 9C60 98 36 76 30 50c-3-10 2-18 12-20z")),
    "messages": ("#238dff", "#1a3fd2", F("M64 34c-22 0-38 13-38 30 0 9 5 17 13 22l-4 14 18-8q5 2 11 2c22 0 38-13 38-30S86 34 64 34z") + C(48, 64, 5, "#1f66ea") + C(64, 64, 5, "#1f66ea") + C(80, 64, 5, "#1f66ea")),
    "recorder": ("#ff4655", "#c4132a", S("M32 62v4M45 52v24M58 38v52M71 48v32M84 56v16M96 62v4", W, 6.5)),
    "podcast": ("#b24cff", "#5320bf", S("M45 84a28 28 0 1 1 38 0M53 72a15 15 0 1 1 22 0", W, 6) + C(64, 62, 8) + R(58, 76, 12, 26, 6)),
    "games": ("#ff8d3d", "#f4471f", F("M44 44h40c16 0 22 44 12 48-8 3-14-12-20-12H52c-6 0-12 15-20 12-10-4-4-48 12-48z") + S("M40 63h16M48 55v16M72 63h16M80 55v16", "#f8632c", 5)),
    "paint": ("#19e0df", "#068aa0", F("M64 30c-22 0-38 15-38 34s16 34 36 34c10 0 6-10 10-16s30 2 30-18-16-34-38-34z") + "".join(C(x, y, 6.5, "#0aa8b6") for x, y in ((45, 62), (57, 46), (78, 46), (88, 62)))),
    "draw": ("#c257f5", "#3424c0", S("M92 36L62 68", W, 13) + F("M56 66c-20 2-14 22-28 30 16 8 42 2 40-18z")),
    "archive": ("#ffc163", "#f29a3a", FOLDER + S("M64 56v4M64 66v4M64 76v4", "#d98322", 7) + C(64, 86, 6, "#d98322")),
    "cloud": ("#16a0ff", "#0652c9", F("M42 92a20 20 0 0 1-2-40 26 26 0 0 1 50-4 22 22 0 0 1-2 44z")),
    "security": ("#3be27c", "#0e8f62", F("M64 28l32 11v22c0 22-14 33-32 40-18-7-32-18-32-40V39z") + S("M49 64l11 11 20-22", "#1fae6c")),
    "home": ("#3f9dff", "#1d55dc", F("M28 62l36-32 36 32v6h-8v28H74V76H54v20H36V68h-8z")),
    "network": ("#6b3dff", "#3018a8", S("M64 30a34 34 0 1 0 .1 0M30 64h68M64 30c-22 18-22 50 0 68M64 30c22 18 22 50 0 68", W, 5.5)),
    "bluetooth": ("#2f7bff", "#0b33c9", S("M48 48l32 32-16 16V32l16 16-32 32", W, 7)),
    "wifi": ("#16c9c6", "#07708c", S("M30 54q34-30 68 0M42 69q22-19 44 0M54 83q10-8 20 0") + C(64, 95, 6)),
    "power": ("#50516a", "#24253a", S("M64 30v32M46 42a30 30 0 1 0 36 0")),
    "updates": ("#35e0a8", "#077c7c", S("M36 56a29 29 0 0 1 53-7M92 72a29 29 0 0 1-53 7M90 32v18H72M38 96V78h18", W, 7)),
    "help": ("#ff9b2f", "#f4312f", S("M48 50c0-24 34-22 32-2 0 12-16 13-16 29", W, 10) + C(64, 96, 6.5)),
    "monitor": ("#22c7c9", "#0b6f8a", R(28, 36, 72, 56, 9, W, .3) + S("M34 70h12l9-22 11 34 8-22 6 10h14", W, 6)),
    "printers": ("#4aa9ff", "#2450e0", R(42, 28, 44, 24, 5) + R(28, 48, 72, 36, 9) + R(42, 70, 44, 30, 5) + S("M50 80h28M50 90h20", "#2f6fe8", 5)),
    "displays": ("#8560ff", "#3b22c4", S("M32 36h64v44H32zM64 80v16M46 97h36", W, 7)),
    "sound": ("#4cd97b", "#0d8467", F("M30 52h16l22-18v60L46 76H30z") + S("M80 50q10 14 0 28M92 40q20 24 0 48", W, 6.5)),
    "accessibility": ("#22a0ff", "#0850ee", C(64, 36, 9) + S("M34 52l30 6 30-6M64 58v18l-14 24M64 76l14 24", W, 8)),
}

# which app and system icon names use which drawing
ALIASES = {
    "files": "system-file-manager org.kde.dolphin dolphin",
    "browser": "chromium web-browser internet-web-browser",
    "settings": "preferences-system systemsettings org.kde.systemsettings",
    "store": "plasmadiscover system-software-install",
    "terminal": "utilities-terminal org.kde.konsole konsole",
    "calculator": "accessories-calculator org.kde.kcalc",
    "gallery": "gwenview org.kde.gwenview", "music": "multimedia-audio-player",
    "calendar": "office-calendar", "resources": "net.nokyan.Resources",
    "notes": "kate kwrite org.kde.kate accessories-text-editor", "mail": "internet-mail",
    "weather": "weather-app", "maps": "maps-app", "video": "vlc multimedia-video-player",
    "camera": "camera-photo spectacle org.kde.spectacle", "clock": "preferences-system-time kclock",
    "contacts": "x-office-address-book", "phone": "phone-app", "messages": "internet-chat",
    "recorder": "audio-recorder", "podcast": "podcast-app", "games": "applications-games",
    "paint": "kolourpaint", "draw": "applications-graphics", "archive": "ark org.kde.ark",
    "cloud": "cloud-app", "security": "preferences-security", "home": "go-home-app",
    "network": "preferences-system-network", "bluetooth": "preferences-system-bluetooth",
    "wifi": "preferences-system-network-wireless", "power": "preferences-system-power-management",
    "updates": "system-software-update", "help": "system-help help-browser",
    "monitor": "utilities-system-monitor", "printers": "printer preferences-devices-printer",
    "displays": "preferences-desktop-display", "sound": "preferences-desktop-sound",
    "accessibility": "preferences-desktop-accessibility",
}
# the launcher button shows the ArcOS arc instead of the KDE logo
ARC_NAMES = ("arcos", "start-here-kde", "start-here-kde-symbolic", "start-here-kde-plasma", "start-here")


def app_icon(name):
    c1, c2, glyph = SHEET[name]
    if glyph == "GEAR":
        return icon_gear()
    defs, body = squircle("i" + name, c1, c2)
    return svg(defs, body + glyph)


INDEX = """[Icon Theme]
Name=ArcOS Sonora
Comment=Icons for ArcOS Sonora, made by Fuzion
Inherits=Papirus,hicolor
Directories=scalable/apps,scalable/places,scalable/mimetypes

[scalable/apps]
Size=128
MinSize=16
MaxSize=512
Type=Scalable
Context=Applications

[scalable/places]
Size=128
MinSize=16
MaxSize=512
Type=Scalable
Context=Places

[scalable/mimetypes]
Size=128
MinSize=16
MaxSize=512
Type=Scalable
Context=MimeTypes
"""


def write(path, text):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write(text)


def build(out):
    write(os.path.join(out, "index.theme"), INDEX)
    for key, names in ALIASES.items():
        for name in [key + "-arcos"] + names.split():
            write(os.path.join(out, "scalable", "apps", name + ".svg"), app_icon(key))
    for name in ARC_NAMES:
        write(os.path.join(out, "scalable", "apps", name + ".svg"), icon_arcos())
    for name, glyph in folder_glyphs().items():
        write(os.path.join(out, "scalable", "places", name + ".svg"), folder("f" + name.replace("-", ""), glyph))
    write(os.path.join(out, "scalable", "mimetypes", "inode-directory.svg"), folder("fdir"))
    write(os.path.join(out, "scalable", "places", "user-trash.svg"), icon_trash(False))
    write(os.path.join(out, "scalable", "places", "user-trash-full.svg"), icon_trash(True))
    # the menu bar logo (the arc line only)
    write(os.path.join(out, "logo", "arc-logo-black.svg"), logo_line("#000000"))
    write(os.path.join(out, "logo", "arc-logo-white.svg"), logo_line("#ffffff"))


if __name__ == "__main__":
    build(sys.argv[1] if len(sys.argv) > 1 else "ArcOS-Sonora")
