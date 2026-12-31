#!/usr/bin/env python3
"""arcos-cc - system actions for the ArcOS Control Center. Every command prints one JSON object."""
import json
import os
import re
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import arcos_ui as U  # noqa: E402


def run(*cmd, timeout=6):
    """(exit code, output). Never raises, so a missing tool cannot break the panel."""
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout,
                           stdin=subprocess.DEVNULL, env=dict(os.environ, LC_ALL="C.UTF-8"))
        return p.returncode, (p.stdout if p.returncode == 0 else p.stdout + p.stderr).strip()
    except (OSError, subprocess.TimeoutExpired) as e:
        return 1, str(e)


def nm_split(line):
    return [x.replace("\\:", ":").replace("\\\\", "\\") for x in re.split(r"(?<!\\):", line)]


def wifi_adapter():
    rc, out = run("nmcli", "-t", "-f", "TYPE", "device")
    return rc == 0 and "wifi" in out.split()


def volume():
    rc, out = run("wpctl", "get-volume", "@DEFAULT_AUDIO_SINK@")
    m = re.search(r"Volume:\s*([\d.]+)", out)
    return (round(float(m.group(1)) * 100) if rc == 0 and m else -1), "MUTED" in out


def brightness():
    """Screen brightness in percent, or -1 when there is no backlight (most virtual machines)."""
    rc, out = run("brightnessctl", "-m", "-c", "backlight")
    parts = out.split(",")
    return int(parts[3].rstrip("%")) if rc == 0 and len(parts) > 4 else -1


def status():
    d = {"kind": "status", "wifiAvailable": wifi_adapter(), "wifiOn": False, "wifiName": ""}
    if d["wifiAvailable"]:
        d["wifiOn"] = run("nmcli", "radio", "wifi")[1] == "enabled"
        for line in run("nmcli", "-t", "-f", "ACTIVE,SSID", "device", "wifi", "list", "--rescan", "no")[1].splitlines():
            p = nm_split(line)
            if p[0] == "yes" and len(p) > 1:
                d["wifiName"] = p[1]
    rc, out = run("bluetoothctl", "show", timeout=3)
    d["btAvailable"] = rc == 0 and "Powered:" in out
    d["btOn"] = "Powered: yes" in out
    rc, out = run("bluetoothctl", "devices", "Connected", timeout=3) if d["btOn"] else (1, "")
    m = re.search(r"^Device \S+ (.+)$", out, re.M)
    d["btName"] = m.group(1) if rc == 0 and m else ""
    d["volume"], d["muted"] = volume()
    d["brightness"] = brightness()
    d["nightLight"] = bool(U.get_value("night_light.enabled", False))
    rc, out = run("playerctl", "metadata", "--format", "{{status}}\t{{title}}\t{{artist}}")
    state, title, artist = (out.split("\t") + ["", "", ""])[:3] if rc == 0 else ("", "", "")
    d["mediaPlaying"] = state == "Playing"
    d["mediaTitle"] = " \u2014 ".join(x for x in (title, artist) if x)
    return d


def wifi_list(message=""):
    saved = set()
    for line in run("nmcli", "-t", "-f", "NAME,TYPE", "connection", "show")[1].splitlines():
        p = nm_split(line)
        if len(p) > 1 and p[1] == "802-11-wireless":
            saved.add(p[0])
    rows, seen = [], set()
    out = run("nmcli", "-t", "-f", "IN-USE,SSID,SIGNAL,SECURITY", "device", "wifi", "list", timeout=15)[1]
    for line in out.splitlines():
        p = nm_split(line)
        if len(p) < 4 or not p[1] or p[1] in seen:
            continue
        seen.add(p[1])
        rows.append({"ssid": p[1], "signal": int(p[2] or 0), "secure": p[3] not in ("", "--"),
                     "active": p[0] == "*", "saved": p[1] in saved})
    rows.sort(key=lambda r: (not r["active"], -r["signal"]))
    return {"kind": "wifi", "rows": rows, "message": message}


def bt_list(message=""):
    rows = []
    for line in run("bluetoothctl", "devices", timeout=4)[1].splitlines():
        m = re.match(r"Device ([0-9A-F:]{17}) (.*)", line)
        # nameless devices show their address as the name; they only clutter the list
        if m and m.group(2) != m.group(1).replace(":", "-"):
            info = run("bluetoothctl", "info", m.group(1), timeout=3)[1]
            rows.append({"mac": m.group(1), "name": m.group(2), "connected": "Connected: yes" in info,
                         "paired": "Paired: yes" in info})
    rows.sort(key=lambda r: (not r["connected"], not r["paired"], r["name"].lower()))
    show = run("bluetoothctl", "show", timeout=3)[1]
    return {"kind": "bt", "rows": rows, "message": message, "on": "Powered: yes" in show}


def bt_connect(mac):
    """Pair first if this is a new device."""
    if "Paired: yes" not in run("bluetoothctl", "info", mac, timeout=4)[1]:
        rc, out = run("bluetoothctl", "--agent", "NoInputNoOutput", "pair", mac, timeout=30)
        if rc or "Failed to pair" in out:
            return "Could not pair. Put the device in pairing mode, then press Search."
    run("bluetoothctl", "trust", mac, timeout=5)
    rc, out = run("bluetoothctl", "connect", mac, timeout=25)
    return "" if rc == 0 and "Failed" not in out else "Paired, but it did not connect. Try again."


def parse_sinks(text):
    """Output devices from `wpctl status`: the Audio section's Sinks list only (no microphones)."""
    rows, audio, sinks = [], False, False
    for line in text.splitlines():
        if re.match(r"^[A-Za-z]", line):
            audio = line.startswith("Audio")
        elif audio and re.search(r"[\u251c\u2514]\u2500 ", line):
            sinks = line.rstrip().endswith("Sinks:")
        elif audio and sinks:
            m = re.search(r"(\*)?\s*(\d+)\.\s+(.+?)(?:\s+\[vol:.*)?$", line)
            if m:
                rows.append({"id": m.group(2), "name": m.group(3).strip(), "active": bool(m.group(1))})
    return rows


def sink_list():
    return {"kind": "sinks", "rows": parse_sinks(run("wpctl", "status")[1]), "message": ""}


def main(argv):
    cmd, args = (argv[0] if argv else "status"), argv[1:]
    if cmd == "status":
        return status()
    if cmd == "wifi":
        return wifi_list()
    if cmd == "bt":
        return bt_list()
    if cmd == "sinks":
        return sink_list()
    if cmd == "volume":
        v = max(0, min(100, int(args[0])))
        run("wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "0")
        run("wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", "%d%%" % v)
    elif cmd == "brightness":
        run("brightnessctl", "-c", "backlight", "set", "%d%%" % max(5, min(100, int(args[0]))))
    elif cmd == "night":
        U.set_value("night_light.enabled", args[0] == "on")
    elif cmd == "wifi-power":
        run("nmcli", "radio", "wifi", args[0])
        return wifi_list()
    elif cmd == "wifi-connect":
        extra = ["password", args[1]] if len(args) > 1 else []
        rc, _ = run("nmcli", "--wait", "20", "device", "wifi", "connect", args[0], *extra, timeout=25)
        return wifi_list("" if rc == 0 else "Could not connect. Check the password and try again.")
    elif cmd == "bt-power":
        if args[0] == "on":
            run("rfkill", "unblock", "bluetooth")   # a blocked radio refuses to power on
        rc, _ = run("bluetoothctl", "power", args[0], timeout=10)
        return bt_list("" if rc == 0 else "Bluetooth could not be switched " + args[0] + ".")
    elif cmd == "bt-scan":
        run("bluetoothctl", "--timeout", "8", "scan", "on", timeout=14)
        return bt_list()
    elif cmd == "bt-connect":
        return bt_list(bt_connect(args[0]))
    elif cmd == "bt-disconnect":
        rc, _ = run("bluetoothctl", "disconnect", args[0], timeout=20)
        return bt_list("" if rc == 0 else "Could not disconnect.")
    elif cmd == "sink":
        run("wpctl", "set-default", args[0])
        return sink_list()
    return {"kind": "done"}


if __name__ == "__main__":
    print(json.dumps(main(sys.argv[1:])))
