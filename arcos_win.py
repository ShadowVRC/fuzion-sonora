#!/usr/bin/env python3
"""arcos-win - window actions for ArcOS on Hyprland. No window of its own.

   arcos-win close | minimize | maximize | restore      act on the active window / all minimised
   arcos-win minimize-window ADDR                       minimise one window (any window)
   arcos-win maximize-window ADDR                       maximise to the work area, or restore the old box
   arcos-win restore-window ADDR                        bring one minimised window back and focus it
   arcos-win daemon                                     watch Hyprland and make app Maximize buttons behave
   arcos-win doctor                                     print what this Hyprland answers to (for bug reports)

Why this exists (found by investigation, see CHANGES.md):
 * Hyprland ignores an app's own Minimise button (xdg_toplevel.set_minimized): nothing is emitted.
 * Hyprland's built-in "maximized" state is unreliable for floating windows (one maximised window per
   workspace, windows shrink when another opens, wrong stacking). So Maximise here means: remember the
   window's box, then move/resize it to the work area (screen minus the taskbar and gaps). The same
   request again restores the box. Every action is verified against `hyprctl clients -j` afterwards and
   logged to ~/.cache/arcos/win.log, so a wrong guess shows up in the log instead of failing silently.
Minimised windows are parked on the hidden workspace "special:minimized" and tagged "minimized".
"""
import fcntl
import json
import os
import select
import socket
import subprocess
import sys
import time

HOME = os.path.expanduser("~")
CACHE = os.path.join(os.environ.get("XDG_CACHE_HOME", os.path.join(HOME, ".cache")), "arcos")
CFG = os.path.join(os.environ.get("XDG_CONFIG_HOME", os.path.join(HOME, ".config")), "arcos")
STATE = os.path.join(CACHE, "win-state.json")
LOG = os.path.join(CACHE, "win.log")
HYPRCTL = os.environ.get("ARCOS_HYPRCTL", "hyprctl")
MINIMIZED_WS = "special:minimized"


# ---- small helpers -----------------------------------------------------------------------------
def log(msg):
    try:
        os.makedirs(CACHE, exist_ok=True)
        if os.path.exists(LOG) and os.path.getsize(LOG) > 200000:
            os.replace(LOG, LOG + ".old")
        with open(LOG, "a", encoding="utf-8") as f:
            f.write("%s %s\n" % (time.strftime("%H:%M:%S"), msg))
    except OSError:
        pass


def run(cmd, timeout=3):
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
        return p.returncode, (p.stdout or "") + (p.stderr or "")
    except (OSError, subprocess.SubprocessError) as e:
        return 1, str(e)


def hjson(*args):
    rc, out = run([HYPRCTL] + list(args) + ["-j"])
    if rc != 0:
        return None
    try:
        return json.loads(out)
    except ValueError:
        return None


def clients():
    return hjson("clients") or []


def monitors():
    return hjson("monitors") or []


def addr(a):
    a = str(a).strip().lower()
    return a if a.startswith("0x") else "0x" + a


def find(a):
    a = addr(a)
    for c in clients():
        if addr(c.get("address", "")) == a:
            return c
    return None


def active():
    w = hjson("activewindow")
    return w if isinstance(w, dict) and w.get("address") else None


def ws_name(c):
    return str((c.get("workspace") or {}).get("name", ""))


def lua(code):
    rc, out = run([HYPRCTL, "eval", code])
    bad = rc != 0 or any(w in out.lower() for w in ("error", "unknown", "invalid", "not found"))
    return not bad, out.strip()


def dispatch(text):
    rc, out = run([HYPRCTL, "dispatch", text])
    bad = rc != 0 or any(w in out.lower() for w in ("error", "unknown", "invalid", "not found"))
    return not bad, out.strip()


def wait_for(check, timeout=0.6):
    end = time.time() + timeout
    while True:
        if check():
            return True
        if time.time() > end:
            return False
        time.sleep(0.05)


def attempt(label, strategies, verify):
    """Try each (name, function) until `verify()` is true. Logs which one worked."""
    for name, fn in strategies:
        try:
            ok, out = fn()
        except Exception as e:  # noqa: BLE001
            ok, out = False, str(e)
        if verify and wait_for(verify):
            log("%s: ok via %s" % (label, name))
            return True
        log("%s: %s did not take effect (%s)" % (label, name, out[:80].replace("\n", " ")))
    log("%s: FAILED, no method worked" % label)
    return False


# ---- saved boxes -------------------------------------------------------------------------------
def load_state():
    try:
        with open(STATE, "r", encoding="utf-8") as f:
            d = json.load(f)
        if isinstance(d, dict) and isinstance(d.get("max"), dict):
            return d
    except (OSError, ValueError):
        pass
    return {"max": {}}


def save_state(d):
    try:
        os.makedirs(CACHE, exist_ok=True)
        tmp = STATE + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(d, f)
        os.replace(tmp, STATE)
    except OSError:
        pass


def gap():
    try:
        with open(os.path.join(CFG, "ui.json"), "r", encoding="utf-8") as f:
            return int(json.load(f).get("effects", {}).get("gap", 10))
    except (OSError, ValueError, AttributeError, TypeError):
        return 10


def box(c):
    at, size = c.get("at") or [0, 0], c.get("size") or [0, 0]
    return {"x": int(at[0]), "y": int(at[1]), "w": int(size[0]), "h": int(size[1])}


def work_area(c):
    """Screen minus reserved areas (the taskbar) and the outer gap, in layout pixels."""
    mons = monitors()
    m = next((m for m in mons if m.get("id") == c.get("monitor")), mons[0] if mons else None)
    if not m:
        return None
    scale = float(m.get("scale") or 1)
    w, h = float(m.get("width", 0)) / scale, float(m.get("height", 0)) / scale
    if int(m.get("transform", 0)) % 2 == 1:
        w, h = h, w
    left, top, right, bottom = (list(m.get("reserved") or [0, 0, 0, 0]) + [0, 0, 0, 0])[:4]   # left, top, right, bottom
    g = gap()
    return {"x": int(m.get("x", 0) + left + g), "y": int(m.get("y", 0) + top + g),
            "w": int(w - left - right - 2 * g), "h": int(h - top - bottom - 2 * g)}


def near(a, b, tol=6):
    return all(abs(a[k] - b[k]) <= tol for k in ("x", "y", "w", "h"))


# ---- verified window operations ------------------------------------------------------------------
def set_box(a, b):
    sel = "address:" + addr(a)

    def legacy():
        return run_batch(["dispatch resizewindowpixel exact %d %d,%s" % (b["w"], b["h"], sel),
                          "dispatch movewindowpixel exact %d %d,%s" % (b["x"], b["y"], sel)])

    def luaform():
        ok1, o1 = lua('hl.dispatch(hl.dsp.window.resize({ x = %d, y = %d, exact = true, window = "%s" }))' % (b["w"], b["h"], sel))
        ok2, o2 = lua('hl.dispatch(hl.dsp.window.move({ x = %d, y = %d, exact = true, window = "%s" }))' % (b["x"], b["y"], sel))
        return ok1 and ok2, o1 + o2

    def verify():
        c = find(a)
        return bool(c) and near(box(c), b, 4)
    return attempt("set box %s" % addr(a), [("hyprctl dispatch", legacy), ("hyprctl eval (Lua)", luaform)], verify)


def run_batch(cmds):
    rc, out = run([HYPRCTL, "--batch", " ; ".join(cmds)])
    bad = rc != 0 or any(w in out.lower() for w in ("error", "unknown", "invalid", "not found"))
    return not bad, out.strip()


def leave_maximized_state(a):
    """Take the window out of Hyprland's own maximized state (it then returns to its own box)."""
    c = find(a)
    if not c or c.get("fullscreen") != 1:
        return True
    sel = "address:" + addr(a)

    def luaform():
        return lua('hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "unset", window = "%s" }))' % sel)

    def legacy():
        dispatch("focuswindow " + sel)
        return dispatch("fullscreen 1")
    return attempt("leave maximized %s" % addr(a), [("hyprctl eval (Lua)", luaform), ("hyprctl dispatch", legacy)],
                   lambda: (find(a) or {}).get("fullscreen") != 1)


def maximize(a):
    c = find(a)
    area = work_area(c) if c else None
    if not c or not area:
        log("maximize %s: window or monitor not found" % a)
        return False
    leave_maximized_state(a)
    c = find(a) or c
    saved = box(c)
    if near(saved, area, 12):       # it was already as large as the work area: restore to a sensible size
        saved = {"x": area["x"] + area["w"] // 8, "y": area["y"] + area["h"] // 8,
                 "w": area["w"] * 3 // 4, "h": area["h"] * 3 // 4}
    if set_box(a, area):
        st = load_state()
        st["max"][addr(a)] = saved
        save_state(st)
        log("maximized %s box %s -> %s" % (addr(a), saved, area))
        return True
    return False


def restore_box(a):
    st = load_state()
    saved = st["max"].get(addr(a))
    if not saved:
        return False
    leave_maximized_state(a)
    ok = set_box(a, saved)
    st = load_state()
    st["max"].pop(addr(a), None)
    save_state(st)
    log("restored %s -> %s (%s)" % (addr(a), saved, "ok" if ok else "FAILED"))
    return ok


def toggle_maximize(a):
    if addr(a) in load_state()["max"]:
        return restore_box(a)
    return maximize(a)


def minimize_active():
    w = active()
    if not w:
        return False
    a = addr(w["address"])

    def luaform():
        return lua('local w = hl.get_active_window(); if w then '
                   'hl.dispatch(hl.dsp.window.tag({ tag = "minimized", window = w })); '
                   'hl.dispatch(hl.dsp.window.move({ workspace = "%s", follow = false })) end' % MINIMIZED_WS)

    def legacy():
        return dispatch("movetoworkspacesilent " + MINIMIZED_WS)
    return attempt("minimize %s" % a, [("hyprctl eval (Lua)", luaform), ("hyprctl dispatch", legacy)],
                   lambda: ws_name(find(a) or {}) == MINIMIZED_WS)


def focus(a):
    sel = "address:" + addr(a)
    attempt("focus %s" % addr(a), [("hyprctl eval (Lua)", lambda: lua('hl.dispatch(hl.dsp.focus({ window = "%s" }))' % sel)),
                                   ("hyprctl dispatch", lambda: dispatch("focuswindow " + sel))],
            lambda: addr((active() or {}).get("address", "0")) == addr(a))


def minimize_window(a):
    w = active()
    if not w or addr(w["address"]) != addr(a):
        focus(a)
    return minimize_active()


def restore_window(a):
    c = find(a)
    if not c:
        return False
    ws = (hjson("activeworkspace") or {}).get("id", 1)
    sel = "address:" + addr(a)

    def luaform():
        return lua('hl.dispatch(hl.dsp.window.move({ workspace = hl.get_active_workspace(), window = "%s" })); '
                   'hl.dispatch(hl.dsp.window.clear_tags({ window = "%s" }))' % (sel, sel))

    def legacy():
        return dispatch("movetoworkspacesilent %s,%s" % (ws, sel))
    ok = attempt("restore %s" % addr(a), [("hyprctl eval (Lua)", luaform), ("hyprctl dispatch", legacy)],
                 lambda: ws_name(find(a) or {}) != MINIMIZED_WS)
    focus(a)
    return ok


def restore_all():
    for c in clients():
        if ws_name(c) == MINIMIZED_WS:
            restore_window(c["address"])


# ---- daemon: make an app's own Maximise button / title-bar double-click behave ------------------
def reconcile():
    cl = {addr(c["address"]): c for c in clients() if c.get("address")}
    st = load_state()
    changed = False
    for a in list(st["max"]):
        if a not in cl:
            del st["max"][a]
            changed = True
    if changed:
        save_state(st)
    for a, c in cl.items():
        if c.get("fullscreen") == 1 and c.get("floating", True):
            # the app (or Hyprland) put the window into Hyprland's maximized state: do our own maximize/restore
            log("request: %s entered Hyprland maximized state (%s)" % (a, "restore" if a in st["max"] else "maximize"))
            if a in st["max"]:
                restore_box(a)
            else:
                maximize(a)
            return True
        if a in st["max"]:
            area = work_area(c)
            if area and not near(box(c), area, 8) and ws_name(c) != MINIMIZED_WS:
                log("forget %s: it was moved or resized by hand" % a)
                del st["max"][a]
                save_state(st)
    return False


def socket_path():
    rt, sig = os.environ.get("XDG_RUNTIME_DIR"), os.environ.get("HYPRLAND_INSTANCE_SIGNATURE")
    return "%s/hypr/%s/.socket2.sock" % (rt, sig) if rt and sig else None


def daemon():
    os.makedirs(CACHE, exist_ok=True)
    lock = open(os.path.join(CACHE, "win.lock"), "w")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except OSError:
        return 0        # already running
    log("daemon started")
    seen = set()
    path = socket_path()
    while True:
        if not path or not os.path.exists(path):
            time.sleep(2)
            path = socket_path()
            continue
        s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
        try:
            s.connect(path)
        except OSError:
            time.sleep(2)
            continue
        buf, due, last_beat = b"", None, time.time()
        while True:
            now = time.time()
            wait = 0.5 if due is None else max(0.0, due - now)
            r, _, _ = select.select([s], [], [], wait)
            if r:
                data = s.recv(65536)
                if not data:
                    break
                buf += data
                while b"\n" in buf:
                    line, buf = buf.split(b"\n", 1)
                    name = line.decode("utf-8", "replace").split(">>", 1)[0]
                    if name not in seen:
                        seen.add(name)
                        log("first event seen: " + name)
                    if name in ("fullscreen", "openwindow", "closewindow", "movewindowv2", "movewindow",
                                "changefloatingmode", "activewindowv2", "workspacev2", "minimized"):
                        due = time.time() + 0.06
            now = time.time()
            if due is not None and now >= due:
                due = None
                reconcile()
                last_beat = time.time()
            elif now - last_beat >= 1.0:          # safety net in case an event name differs
                last_beat = now
                reconcile()
        s.close()
        log("lost the Hyprland socket, reconnecting")
        time.sleep(1)


def doctor():
    print("hyprctl version:", run([HYPRCTL, "version"])[1].splitlines()[0:2])
    print("hyprctl eval works:", lua("local w = hl.get_active_window()"))
    a = active()
    print("active window keys:", sorted(a.keys()) if a else None)
    if a:
        print("active window:", {k: a.get(k) for k in ("address", "class", "floating", "fullscreen", "fullscreenClient", "at", "size", "monitor")})
        print("hyprctl dispatch works:", dispatch("focuswindow address:" + addr(a["address"])))
    for m in monitors():
        print("monitor", m.get("name"), {k: m.get(k) for k in ("id", "x", "y", "width", "height", "scale", "transform", "reserved")})
        if a:
            print("work area:", work_area(a))
    print("log file:", LOG)
    return 0


def main(argv):
    cmd = argv[1] if len(argv) > 1 else ""
    arg = argv[2] if len(argv) > 2 else None
    if cmd == "close":
        ok, _ = lua('hl.dispatch(hl.dsp.window.close())')
        if not ok:
            dispatch("killactive")
    elif cmd == "maximize":
        w = active()
        if w:
            toggle_maximize(w["address"])
    elif cmd == "minimize":
        minimize_active()
    elif cmd == "restore":
        restore_all()
    elif cmd == "minimize-window" and arg:
        minimize_window(arg)
    elif cmd == "maximize-window" and arg:
        toggle_maximize(arg)
    elif cmd == "restore-window" and arg:
        restore_window(arg)
    elif cmd == "daemon":
        return daemon()
    elif cmd == "doctor":
        return doctor()
    else:
        print(__doc__)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
