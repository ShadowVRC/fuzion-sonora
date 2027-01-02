#!/usr/bin/env python3
"""Fetch popular apps and games from Flathub into flathub.js. Run: python3 import_flathub.py"""
import json, os, sys, time, traceback, urllib.request

# always save next to this script, wherever it was started from
OUTPUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "flathub.js")

BASE = "https://flathub.org/api/v2/collection"
# path -> how many to fetch
SOURCES = {"popular": 100, "category/Game": 60}
CATEGORY = {"game": "games", "office": "productivity", "network": "internet",
            "audiovideo": "media", "graphics": "graphics"}

# Flathub IDs of the entries already built into the store
BUILT_IN = {"chromium": "org.chromium.Chromium", "dolphin": "org.kde.dolphin", "okular": "org.kde.okular",
            "gwenview": "org.kde.gwenview", "haruna": "org.kde.haruna", "elisa": "org.kde.elisa",
            "kwrite": "org.kde.kwrite", "ark": "org.kde.ark", "spectacle": "org.kde.spectacle",
            "kcalc": "org.kde.kcalc", "kclock": "org.kde.kclock", "kamoso": "org.kde.kamoso",
            "onlyoffice": "org.onlyoffice.desktopeditors", "blender": "org.blender.Blender",
            "obs": "com.obsproject.Studio", "steam": "com.valvesoftware.Steam",
            "discord": "com.discordapp.Discord", "gimp": "org.gimp.GIMP", "bitwarden": "com.bitwarden.desktop"}

def built_in_icons():
    icons = {}
    for sample, app_id in BUILT_IN.items():
        url = f"https://flathub.org/api/v2/appstream/{app_id}"
        try:
            with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "ArcOS-Store-Importer/0.1"}), timeout=30) as r:
                icons[sample] = json.load(r).get("icon") or ""
        except Exception:
            print("No icon found for", sample)
        time.sleep(0.2)
    return icons

def fetch(path, count):
    req = urllib.request.Request(f"{BASE}/{path}?page=1&per_page={count}",
                                 headers={"User-Agent": "ArcOS-Store-Importer/0.1"})
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.load(r)["hits"]

def convert(hit):
    cats = hit.get("main_categories") or []
    cats = [cats] if isinstance(cats, str) else cats
    category = next((CATEGORY[c.lower()] for c in cats if c.lower() in CATEGORY), "utilities")
    return {"id": hit["app_id"], "name": hit["name"], "summary": hit.get("summary") or "",
            "developer": hit.get("developer_name") or "", "icon": hit.get("icon") or "",
            "category": category, "installSource": "Flathub"}

def main():
    apps = {}
    for path, count in SOURCES.items():
        for hit in fetch(path, count):
            if hit.get("type", "desktop-application") not in ("desktop-application", "desktop"):
                continue
            if hit.get("app_id") and hit.get("name"):
                apps.setdefault(hit["app_id"], convert(hit))
        time.sleep(1)
    if not apps:
        raise SystemExit("No apps returned, so flathub.js was left unchanged.")
    with open(OUTPUT, "w", encoding="utf-8") as f:
        f.write("window.FLATHUB=" + json.dumps(list(apps.values())) + ";window.LINUX_ICONS=" + json.dumps(built_in_icons()) + ";")
    print(f"Saved {len(apps)} apps to {OUTPUT}")

if __name__ == "__main__":
    print("Downloading from Flathub...")
    try:
        main()
    except (Exception, SystemExit):
        traceback.print_exc()
    if sys.stdin and sys.stdin.isatty():
        input("\nPress Enter to close.")
