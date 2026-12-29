#!/usr/bin/env python3
"""The administrator half of first-start setup. Reads one JSON request on stdin, prints one JSON answer.
Only works while /var/lib/arcos/needs-setup exists."""
import json
import os
import re
import subprocess
import sys

ROOT = os.environ.get("ARCOS_ROOT", "")   # for tests
MARKER = ROOT + "/var/lib/arcos/needs-setup"
LAYOUTS = {("us", ""), ("gb", ""), ("de", ""), ("fr", ""), ("bg", "phonetic"), ("bg", "")}
RESERVED = {"root", "arcos-setup", "liveuser", "bin", "daemon", "mail", "ftp", "http", "nobody", "dbus",
            "systemd", "sddm", "gdm", "git", "uuidd", "admin", "wheel", "sys", "adm", "lp", "games"}


class SetupError(Exception):
    pass


def run(*cmd, stdin=None, check=True):
    p = subprocess.run(cmd, input=stdin, capture_output=True, text=True, timeout=150)
    if check and p.returncode:
        raise SetupError((p.stderr or p.stdout).strip()[-200:])
    return p.returncode, p.stdout


def write(path, text):
    full = ROOT + path
    os.makedirs(os.path.dirname(full), exist_ok=True)
    with open(full, "w", encoding="utf-8") as f:
        f.write(text)


def nm_split(line):
    return [x.replace("\\:", ":") for x in re.split(r"(?<!\\):", line)]


def scan(_req):
    rows = {}
    out = run("nmcli", "-t", "-f", "SSID,SIGNAL,SECURITY", "device", "wifi", "list", "--rescan", "yes", check=False)[1]
    for line in out.splitlines():
        p = nm_split(line)
        if len(p) >= 3 and p[0] and p[0] not in rows:
            signal = int(p[1] or 0)
            rows[p[0]] = {"ssid": p[0], "signal": 1 + min(3, signal // 26), "secure": p[2] not in ("", "--")}
    return {"networks": sorted(rows.values(), key=lambda r: -r["signal"])}


def join(req):
    cmd = ["nmcli", "--wait", "25", "device", "wifi", "connect", str(req["ssid"])]
    if req.get("password"):
        cmd += ["password", str(req["password"])]
    if run(*cmd, check=False)[0]:
        raise SetupError("Could not connect. Check the password and try again.")
    return {}


def locale(req):
    name = req["payload"]["locale"]
    if not re.fullmatch(r"[a-z]{2}_[A-Z]{2}\.UTF-8", name):
        raise SetupError("Unknown language.")
    path = ROOT + "/etc/locale.gen"
    with open(path, encoding="utf-8") as f:
        text = f.read()
    for wanted in ("en_US.UTF-8", name):
        line = "%s UTF-8" % wanted
        if not re.search(r"(?m)^%s" % re.escape(line), text):
            text = re.sub(r"(?m)^#\s*%s.*$" % re.escape(line), line, text) if "#" + line in text else text + line + "\n"
    write("/etc/locale.gen", text)
    run("locale-gen")
    write("/etc/locale.conf", "LANG=%s\n" % name)
    return {}


def keyboard(req):
    kb = req["payload"]["keyboard"]
    layout, variant = kb["layout"], kb["variant"]
    if (layout, variant) not in LAYOUTS:
        raise SetupError("Unknown keyboard layout.")
    latin = layout != "bg"
    layouts, variants = (layout, variant) if latin else ("us," + layout, "," + variant)
    write("/etc/vconsole.conf", "KEYMAP=%s\n" % ({"gb": "uk", "bg": "us"}.get(layout, layout)))
    write("/etc/skel/.config/kxkbrc", "[Layout]\nUse=true\nLayoutList=%s\nVariantList=%s\n"
          "Options=grp:alt_shift_toggle\nResetOldOptions=true\n" % (layouts, variants))
    write("/etc/X11/xorg.conf.d/00-keyboard.conf",   # the login screen
          'Section "InputClass"\n  Identifier "arcos-keyboard"\n  MatchIsKeyboard "on"\n'
          '  Option "XkbLayout" "%s"\n  Option "XkbVariant" "%s"\n'
          '  Option "XkbOptions" "grp:alt_shift_toggle"\nEndSection\n' % (layouts, variants))
    return {}


def network(_req):
    return {}   # already joined, and NetworkManager has saved it


def privacy(req):
    keys = ("crashReports", "usageStats", "location", "updateCheck")
    write("/etc/arcos/privacy.json", json.dumps({k: bool(req["payload"]["privacy"].get(k)) for k in keys}))
    return {}


def username(req):
    name = req["payload"]["user"]["username"]
    if not re.fullmatch(r"[a-z_][a-z0-9_-]{0,31}", name) or name in RESERVED:
        raise SetupError("Please choose a different username.")
    return name


def user(req):
    name, password = username(req), str(req.get("password", ""))
    full = re.sub(r"[:\n,]", " ", req["payload"]["user"]["fullName"]).strip()
    if not password or "\n" in password:
        raise SetupError("A password is needed.")
    if run("id", name, check=False)[0]:
        run("useradd", "-m", "-G", "wheel", "-s", "/bin/bash", "-c", full, name)
    run("chpasswd", stdin="%s:%s\n" % (name, password))
    write("/etc/sudoers.d/10-wheel", "%wheel ALL=(ALL:ALL) ALL\n")
    os.chmod(ROOT + "/etc/sudoers.d/10-wheel", 0o440)
    return {}


def desktop(req):
    username(req)
    return {}


def finish(req):
    name = username(req)
    if run("id", name, check=False)[0]:
        raise SetupError("The account was not created.")
    with open(ROOT + "/usr/share/arcos/session", encoding="utf-8") as f:
        session = f.read().strip()
    # log straight into the new desktop now
    write("/etc/sddm.conf.d/20-arcos-autologin.conf", "[Autologin]\nUser=%s\nSession=%s\n" % (name, session))
    if req["payload"]["user"].get("requirePassword", True):
        write("/var/lib/arcos/remove-autologin", "")   # from the next start, ask for the password
    os.remove(MARKER)
    run("systemd-run", "--on-active=1", "systemctl", "restart", "sddm")
    return {}


COMMANDS = {f.__name__: f for f in (scan, join, locale, keyboard, network, privacy, user, desktop, finish)}


def main():
    try:
        if not os.path.exists(MARKER):
            raise SetupError("Setup has already been completed.")
        req = json.load(sys.stdin)
        print(json.dumps(COMMANDS[req["cmd"]](req)))
    except (SetupError, OSError, KeyError, ValueError, TypeError, subprocess.SubprocessError) as exc:
        print(json.dumps({"error": str(exc) or "Something went wrong."}))


if __name__ == "__main__":
    main()
