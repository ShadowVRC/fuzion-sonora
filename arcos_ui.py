#!/usr/bin/env python3
"""arcos-ui - Plasma 6 backend for ArcOS Sonora Settings.

   arcos-ui apply            apply everything saved in ~/.config/arcos/ui.json
   arcos-ui set KEY VALUE    save one setting (for example: arcos-ui set scale 1.25) and apply it
   arcos-ui get KEY          print one setting
   arcos-ui info             print the logical screen height
"""
import json
import os
import re
import shutil
import subprocess
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, "/usr/local/lib/arcos")
import arcos_common as C  # noqa: E402

CFG_FILE = os.path.join(C.CFG, "ui.json")
LOCK_CMD = "loginctl lock-session"
GNOME_ACCENTS = ("blue", "teal", "green", "yellow", "orange", "red", "pink", "purple", "slate")

DEFAULTS = {
    "scale": "auto",
    "accent": "coral",
    "monitors": {},
    "night_light": {"enabled": False, "temperature": 4500},
    "input": {"kb_layout": "us", "repeat_rate": 25, "repeat_delay": 600, "sensitivity": 0.0,
              "accel_profile": "adaptive", "natural_scroll": False,
              "touchpad_natural_scroll": True, "tap_to_click": True},
    "power": {"screen_off": 600, "lock": 900, "suspend": 0},
    "effects": {"blur": True, "shadows": True, "animations": True, "rounding": 14, "gap": 10, "border": 1},
    "access": {"text_scale": 1.0, "cursor_size": 24, "reduce_motion": False, "high_contrast": False},
}


def load():
    try:
        with open(CFG_FILE, "r", encoding="utf-8") as f:
            data = json.load(f)
    except (OSError, ValueError):
        data = {}
    cfg = json.loads(json.dumps(DEFAULTS))
    for k, v in data.items():
        if isinstance(v, dict) and isinstance(cfg.get(k), dict):
            cfg[k].update(v)
        else:
            cfg[k] = v
    return cfg


def save(cfg):
    os.makedirs(C.CFG, exist_ok=True)
    with open(CFG_FILE, "w", encoding="utf-8") as f:
        json.dump(cfg, f, indent=2)


def run(cmd, timeout=8):
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
        return p.returncode, (p.stdout or "") + (p.stderr or "")
    except (OSError, subprocess.TimeoutExpired) as e:
        return 1, str(e)


def kwrite(file, group, key, value, val_type=None):
    if not shutil.which("kwriteconfig6"):
        return
    cmd = ["kwriteconfig6", "--notify", "--file", file]
    for g in (group if isinstance(group, (list, tuple)) else [group]):
        cmd += ["--group", str(g)]
    cmd += ["--key", str(key)]
    if val_type:
        cmd += ["--type", val_type]
    cmd.append(str(value))
    run(cmd)


def kwin_reconfigure():
    run(["busctl", "--user", "call", "org.kde.KWin", "/KWin", "org.kde.KWin", "reconfigure"])


def in_session():
    return bool(os.environ.get("WAYLAND_DISPLAY") or os.environ.get("DISPLAY"))


def monitors():
    if not in_session() or not shutil.which("kscreen-doctor"):
        return []
    rc, out = run(["kscreen-doctor", "-j"])
    if rc != 0:
        return []
    try:
        data = json.loads(out)
    except ValueError:
        return []
    result = []
    for o in data.get("outputs", []):
        if not o.get("connected", False):
            continue
        cur_id = o.get("currentModeId")
        modes = o.get("modes", [])
        cur = next((m for m in modes if m.get("id") == cur_id), None) or (modes[0] if modes else {})
        sz = cur.get("size", {})
        avail = []
        for m in modes:
            msz = m.get("size", {})
            rr = m.get("refreshRate", 60.0)
            if msz.get("width") and msz.get("height"):
                avail.append("%dx%d@%.0fHz" % (msz["width"], msz["height"], rr))
        result.append({
            "name": o.get("name", "Display"),
            "description": o.get("name", "Display"),
            "width": sz.get("width", 1920),
            "height": sz.get("height", 1080),
            "refreshRate": cur.get("refreshRate", 60.0),
            "scale": o.get("scale", 1.0),
            "transform": {1: 0, 8: 1, 4: 2, 2: 3}.get(o.get("rotation", 1), 0),
            "availableModes": sorted(set(avail), reverse=True),
        })
    return result


def clamp(v, lo, hi):
    return max(lo, min(hi, v))


def logical_height():
    mons = monitors()
    if not mons:
        return None
    m = mons[0]
    return int(round(m.get("height", 0) / (m.get("scale") or 1)))


def apply_monitors(cfg):
    if not shutil.which("kscreen-doctor"):
        return
    mons = monitors()
    for m in mons:
        name = m.get("name")
        own = cfg.get("monitors", {}).get(name, {})
        args = []
        scale = str(own.get("scale") or cfg.get("scale", "auto"))
        if re.fullmatch(r"[0-9]+(\.[0-9]+)?", scale):
            args.append("output.%s.scale.%s" % (name, scale))
        mode = own.get("mode")
        if mode and re.fullmatch(r"\d+x\d+(@[\d.]+)?", mode):
            args.append("output.%s.mode.%s" % (name, mode))
        if "transform" in own:
            turn = ("none", "right", "inverted", "left")[int(own["transform"]) % 4]
            args.append("output.%s.rotation.%s" % (name, turn))
        if args:
            run(["kscreen-doctor"] + args)


def apply_night_light(cfg):
    """Persistent KWin Night Light. (The "preview" call used before switched itself off after 15 s.)"""
    nl = cfg.get("night_light", {})
    temp = int(clamp(nl.get("temperature", 4500), 2500, 6500))
    values = [("Mode", "Constant"), ("NightTemperature", temp),
              ("Active", "true" if nl.get("enabled") else "false")]
    if not shutil.which("kwriteconfig6"):
        return
    for key, value in values:
        # --notify is what makes the running KWin reload the setting
        run(["kwriteconfig6", "--file", "kwinrc", "--group", "NightColor", "--key", key, "--notify", str(value)])


def apply_accent(cfg):
    colour = C.ACCENTS.get(cfg.get("accent", "coral"), C.ACCENTS["coral"])
    os.makedirs(C.CFG, exist_ok=True)
    with open(os.path.join(C.CFG, "accent"), "w", encoding="utf-8") as f:
        f.write(colour)
    run(["plasma-apply-colorscheme", "--accent-color", colour])


def apply_effects(cfg):
    fx = cfg.get("effects", {})
    reduce = cfg.get("access", {}).get("reduce_motion", False)
    anim = "0" if (reduce or not fx.get("animations", True)) else "0.5"
    kwrite("kdeglobals", "KDE", "AnimationDurationFactor", anim)
    kwrite("kwinrc", "Plugins", "blurEnabled", "true" if fx.get("blur", True) else "false", "bool")
    kwrite("breezerc", "Common", "ShadowSize", "ShadowLarge" if fx.get("shadows", True) else "ShadowNone")
    kwin_reconfigure()


def bus_get(path, iface, prop):
    rc, out = run(["busctl", "--user", "get-property", "org.kde.KWin", path, iface, prop])
    return out.strip() if rc == 0 else ""


def input_devices():
    """(object path, is_touchpad) for every mouse and touchpad KWin knows about."""
    base = "/org/kde/KWin/InputDevice"
    names = re.findall(r'"([^"]+)"', bus_get(base, "org.kde.KWin.InputDeviceManager", "devicesSysNames"))
    found = []
    for name in names:
        path = "%s/%s" % (base, name)
        if bus_get(path, "org.kde.KWin.InputDevice", "pointer") == "b true":
            found.append((path, bus_get(path, "org.kde.KWin.InputDevice", "touchpad") == "b true"))
    return found


def apply_input(cfg):
    inp = cfg.get("input", {})
    kwrite("kcminputrc", "Keyboard", "RepeatDelay", int(inp.get("repeat_delay", 600)))
    kwrite("kcminputrc", "Keyboard", "RepeatRate", int(inp.get("repeat_rate", 25)))
    kwrite("kxkbrc", "Layout", "LayoutList", inp.get("kb_layout", "us"))
    kwrite("kxkbrc", "Layout", "Use", "true", "bool")
    b = lambda v: "true" if v else "false"  # noqa: E731
    flat = inp.get("accel_profile") == "flat"
    # KWin keeps mouse settings per device and saves them itself when set this way
    for path, touchpad in input_devices():
        natural = inp.get("touchpad_natural_scroll", True) if touchpad else inp.get("natural_scroll", False)
        values = [("naturalScroll", "b", b(natural)),
                  ("pointerAcceleration", "d", str(clamp(float(inp.get("sensitivity", 0.0)), -1, 1))),
                  ("pointerAccelerationProfileFlat" if flat else "pointerAccelerationProfileAdaptive", "b", "true")]
        if touchpad:
            values.append(("tapToClick", "b", b(inp.get("tap_to_click", True))))
        for prop, sig, value in values:
            run(["busctl", "--user", "set-property", "org.kde.KWin", path, "org.kde.KWin.InputDevice",
                 prop, sig, "--", value])
    kwin_reconfigure()


def apply_power(cfg):
    pw = cfg.get("power", {})
    lock_sec = int(pw.get("lock", 900))
    kwrite("kscreenlockerrc", "Daemon", "Autolock", "true" if lock_sec > 0 else "false", "bool")
    if lock_sec > 0:
        kwrite("kscreenlockerrc", "Daemon", "Timeout", max(1, lock_sec // 60))
    off, sleep = int(pw.get("screen_off", 600)), int(pw.get("suspend", 0))
    for profile in ("AC", "Battery", "LowBattery"):
        screen, susp = [profile, "Display"], [profile, "SuspendAndShutdown"]
        kwrite("powerdevilrc", screen, "TurnOffDisplayWhenIdle", "true" if off > 0 else "false", "bool")
        if off > 0:
            kwrite("powerdevilrc", screen, "TurnOffDisplayIdleTimeoutSec", off)
        kwrite("powerdevilrc", susp, "AutoSuspendAction", 1 if sleep > 0 else 0)
        if sleep > 0:
            kwrite("powerdevilrc", susp, "AutoSuspendIdleTimeoutSec", sleep)
    run(["busctl", "--user", "call", "org.kde.Solid.PowerManagement", "/org/kde/Solid/PowerManagement",
         "org.kde.Solid.PowerManagement", "refreshStatus"])


def apply_access(cfg):
    acc = cfg.get("access", {})
    size = int(clamp(round(10 * float(acc.get("text_scale", 1.0))), 8, 18))
    kwrite("kdeglobals", "General", "font", "Inter,%d,-1,5,400,0,0,0,0,0" % size)
    cursor = int(acc.get("cursor_size", 24))
    run(["plasma-apply-cursortheme", "--size", str(cursor), "breeze_cursors"])
    apply_effects(cfg)


def apply_all(cfg=None):
    cfg = cfg or load()
    apply_accent(cfg)
    apply_monitors(cfg)
    apply_night_light(cfg)
    apply_effects(cfg)
    apply_input(cfg)
    apply_power(cfg)
    apply_access(cfg)


def set_value(dotted_key, value):
    cfg = load()
    parts = dotted_key.split(".")
    cur = cfg
    for p in parts[:-1]:
        if not isinstance(cur.get(p), dict):
            cur[p] = {}
        cur = cur[p]
    cur[parts[-1]] = value
    save(cfg)
    if parts[0] == "accent":
        apply_accent(cfg)
    elif parts[0] == "night_light":
        apply_night_light(cfg)
    elif parts[0] in ("monitors", "scale"):
        apply_monitors(cfg)
    elif parts[0] == "effects":
        apply_effects(cfg)
    elif parts[0] == "input":
        apply_input(cfg)
    elif parts[0] == "power":
        apply_power(cfg)
    elif parts[0] == "access":
        apply_access(cfg)
    else:
        apply_all(cfg)


def get_value(dotted_key, default=None):
    cur = load()
    for p in dotted_key.split("."):
        if isinstance(cur, dict) and p in cur:
            cur = cur[p]
        else:
            return default
    return cur


def main():
    args = sys.argv[1:]
    if not args or args[0] == "apply":
        apply_all()
    elif args[0] == "set" and len(args) >= 3:
        key, raw = args[1], args[2]
        try:
            val = json.loads(raw)
        except ValueError:
            val = raw
        set_value(key, val)
    elif args[0] == "get" and len(args) >= 2:
        print(json.dumps(get_value(args[1])))
    elif args[0] == "info":
        print(json.dumps({"logical_height": logical_height(), "monitors": monitors()}))


if __name__ == "__main__":
    main()
