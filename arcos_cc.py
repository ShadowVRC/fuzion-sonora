#!/usr/bin/env python3
"""arcos-cc - system actions for the ArcOS Control Center. Every command prints one JSON object."""
import json
import os
import re
import subprocess
import sys
import time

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


TIMERS = os.path.expanduser("~/.cache/arcos/timers")
PROFILES = ["power-saver", "balanced", "performance"]


def show_osd(kind, percent):
    run("busctl", "--user", "call", "org.kde.plasmashell", "/org/kde/osdService",
        "org.kde.osdService", kind, "i", str(percent))


def power_profile():
    rc, out = run("powerprofilesctl", "get")
    return out if rc == 0 else ""


def power_cycle():
    """Move to the next power mode this computer actually offers."""
    have = re.findall(r"^[* ] (\S+):$", run("powerprofilesctl", "list")[1], re.M)
    order = [p for p in PROFILES if p in have]
    if order:
        cur = power_profile()
        run("powerprofilesctl", "set", order[(order.index(cur) + 1) % len(order)] if cur in order else order[0])


def battery(root="/sys/class/power_supply"):
    """(percent or -1, charging) of the computer's own battery."""
    try:
        for name in sorted(os.listdir(root)):
            d = os.path.join(root, name)

            def read(key):
                try:
                    with open(os.path.join(d, key)) as f:
                        return f.read().strip()
                except OSError:
                    return ""
            # scope "Device" is a mouse or headset battery
            if read("type") == "Battery" and read("scope") != "Device" and read("capacity").isdigit():
                return int(read("capacity")), read("status") in ("Charging", "Full")
    except OSError:
        pass
    return -1, False


def tray():
    """The little the dock's status icons need. Runs every few seconds, so keep it cheap."""
    d = {"kind": "tray", "wifi": -1}
    d["volume"], d["muted"] = volume()
    d["battery"], d["charging"] = battery()
    if wifi_adapter():
        d["wifi"] = 0
        for line in run("nmcli", "-t", "-f", "ACTIVE,SIGNAL", "device", "wifi", "list", "--rescan", "no")[1].splitlines():
            p = line.split(":")
            if p[0] == "yes" and len(p) > 1:
                d["wifi"] = 1 if int(p[1] or 0) < 40 else 2 if int(p[1]) < 70 else 3
    return d


def bus(*args):
    rc, out = run("busctl", "--user", "--json=short", *args)
    try:
        return json.loads(out)["data"] if rc == 0 else None
    except (ValueError, KeyError):
        return None


def background_apps():
    """Apps that registered a tray icon, which is how they say they are still running."""
    items = bus("get-property", "org.kde.StatusNotifierWatcher", "/StatusNotifierWatcher",
                "org.kde.StatusNotifierWatcher", "RegisteredStatusNotifierItems") or []
    rows = []
    for item in items:
        service, slash, path = item.partition("/")
        path = slash + path if slash else "/StatusNotifierItem"

        def prop(name):
            return bus("get-property", service, path, "org.kde.StatusNotifierItem", name) or ""
        name = prop("Title") or prop("Id")
        if name:
            rows.append({"service": service, "path": path, "name": name, "icon": prop("IconName")})
    return {"kind": "apps", "rows": rows, "message": ""}


def timer_stop():
    run("systemctl", "--user", "stop", "arcos-timer.timer")
    if os.path.isdir(TIMERS):
        for name in os.listdir(TIMERS):
            if name.endswith(".arctimer"):
                os.remove(os.path.join(TIMERS, name))


def timer_start(seconds):
    """The live bar reads the end time and length from the file name."""
    seconds = max(1, int(seconds))
    timer_stop()
    rc, _ = run("systemd-run", "--user", "--collect", "--unit=arcos-timer", "--on-active=%ds" % seconds,
                "--timer-property=AccuracySec=1s", "/usr/local/bin/arcos-cc", "timer-done")
    if rc == 0:
        os.makedirs(TIMERS, exist_ok=True)
        open(os.path.join(TIMERS, "%d-%d.arctimer" % ((time.time() + seconds) * 1000, seconds)), "w").close()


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
    d["powerProfile"] = power_profile()
    d["battery"], d["charging"] = battery()
    d["appCount"] = len(bus("get-property", "org.kde.StatusNotifierWatcher", "/StatusNotifierWatcher",
                            "org.kde.StatusNotifierWatcher", "RegisteredStatusNotifierItems") or [])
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
    if cmd == "tray":
        return tray()
    if cmd == "apps":
        return background_apps()
    if cmd == "app-open":
        run("busctl", "--user", "call", args[0], args[1], "org.kde.StatusNotifierItem", "Activate", "ii", "0", "0")
        return {"kind": "done"}
    if cmd == "power-cycle":
        power_cycle()
        return status()
    if cmd == "timer-start":
        timer_start(args[0])
        return {"kind": "done"}
    if cmd == "timer-stop":
        timer_stop()
        return {"kind": "done"}
    if cmd == "timer-done":
        timer_stop()
        run("notify-send", "-a", "Timer", "-i", "arcos-settings", "-u", "critical", "Timer", "Time is up")
        return {"kind": "done"}
    if cmd == "volume":
        v = max(0, min(100, int(args[0])))
        run("wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@", "0")
        run("wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", "%d%%" % v)
        show_osd("volumeChanged", v)
    elif cmd == "brightness":
        b = max(5, min(100, int(args[0])))
        run("brightnessctl", "-c", "backlight", "set", "%d%%" % b)
        show_osd("brightnessChanged", b)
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
