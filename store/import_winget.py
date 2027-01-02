#!/usr/bin/env python3
"""Fetch the Windows app list from winget into windows.js. Run: python3 import_winget.py"""
import io, json, os, sqlite3, sys, tempfile, traceback, urllib.request, zipfile

URL = "https://cdn.winget.microsoft.com/cache/source2.msix"
OUTPUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "windows.js")
# components people don't browse for in a store
SKIP = ("Microsoft.VCRedist", "Microsoft.DotNet", "Microsoft.VCLibs", "Microsoft.UI.Xaml")

ICON_DB = "https://raw.githubusercontent.com/marticliment/UniGetUI/main/WebBasedData/screenshot-database-v2.json"
# winget IDs of the entries already built into the store
BUILT_IN = {"notepadpp": ("Notepad++.Notepad++", "Notepad++"), "paintnet": ("dotPDN.PaintDotNet", "Paint.NET"),
            "sevenzip": ("7zip.7zip", "7-Zip"), "sumatrapdf": ("SumatraPDF.SumatraPDF", "SumatraPDF"),
            "foobar2000": ("PeterPawlowski.foobar2000", "foobar2000")}

def key(text):
    return "".join(c for c in text.lower().replace("+", "plus") if c.isalnum())

def load_icons():
    try:
        with urllib.request.urlopen(ICON_DB, timeout=60) as r:
            data = json.load(r)["icons_and_screenshots"]
        return {key(k): v["icon"] for k, v in data.items() if v.get("icon", "").startswith("https://")}
    except Exception as e:
        print("Could not download icons:", e)
        return {}

def find_icon(icons, pid, name):
    for candidate in (pid.split(".", 1)[-1], name, pid):
        if key(candidate) in icons:
            return icons[key(candidate)]
    return ""

def convert(pid, name, version):
    return {"id": "winget:" + pid, "name": name, "summary": pid.split(".")[0],
            "developer": pid.split(".")[0], "version": version, "win": True, "untested": True,
            "limitationNote": "Nobody has checked this app in Wine yet.",
            "color": "#0a64c2", "iconPath": "M4 4h16v16H4z", "category": "windows",
            "installSource": "winget"}

def main():
    req = urllib.request.Request(URL, headers={"User-Agent": "ArcOS-Store-Importer/0.1"})
    with urllib.request.urlopen(req, timeout=120) as r:
        msix = zipfile.ZipFile(io.BytesIO(r.read()))
    with tempfile.TemporaryDirectory() as tmp:
        db = sqlite3.connect(msix.extract("Public/index.db", tmp))
        rows = db.execute("SELECT id, name, latest_version FROM packages ORDER BY name COLLATE NOCASE").fetchall()
        db.close()
    icons = load_icons()
    apps = [dict(convert(*row), icon=find_icon(icons, row[0], row[1])) for row in rows if not row[0].startswith(SKIP)]
    built_in = {k: find_icon(icons, *v) for k, v in BUILT_IN.items()}
    if not apps:
        raise SystemExit("No apps found, so windows.js was left unchanged.")
    with open(OUTPUT, "w", encoding="utf-8") as f:
        f.write("window.WINGET=" + json.dumps(apps) + ";window.WIN_ICONS=" + json.dumps(built_in) + ";")
    print(f"Saved {len(apps)} apps ({sum(bool(a['icon']) for a in apps)} with icons) to {OUTPUT}")

if __name__ == "__main__":
    print("Downloading from winget...")
    try:
        main()
    except (Exception, SystemExit):
        traceback.print_exc()
    if sys.stdin and sys.stdin.isatty():
        input("\nPress Enter to close.")
