#!/usr/bin/env python3
"""arcos-win - window actions Hyprland has no single command for. No window of its own.

   arcos-win close | minimize | maximize | restore      act on the active window / all minimised
   arcos-win restore-window ADDRESS                     bring one minimised window back and focus it

Minimised windows are parked on the hidden workspace "special:minimized" and tagged "minimized".
ArcShell's taskbar shows them and restores them. Hyprland 0.55+ Lua first, the older command as a backup.
"""
import json
import subprocess
import sys


def run(cmd, timeout=3):
    try:
        p = subprocess.run(cmd, capture_output=True, text=True, timeout=timeout)
        return p.returncode, (p.stdout or "") + (p.stderr or "")
    except (OSError, subprocess.SubprocessError) as e:
        return 1, str(e)


def lua(code, legacy=None):
    rc, out = run(["hyprctl", "eval", code])
    bad = rc != 0 or any(w in out.lower() for w in ("error", "unknown", "invalid"))
    if bad and legacy:
        run(["hyprctl", "dispatch", legacy])


def addr(a):
    a = a.strip()
    return a if a.startswith("0x") else "0x" + a


def active_workspace_id():
    rc, out = run(["hyprctl", "activeworkspace", "-j"])
    try:
        return int(json.loads(out).get("id", 1)) if rc == 0 else 1
    except (ValueError, AttributeError):
        return 1


def main(argv):
    cmd = argv[1] if len(argv) > 1 else ""
    if cmd == "close":
        lua('hl.dispatch(hl.dsp.window.close())', "killactive")
    elif cmd == "maximize":
        lua('hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" }))', "fullscreen 1")
    elif cmd == "minimize":
        lua('local w = hl.get_active_window(); if w then '
            'hl.dispatch(hl.dsp.window.tag({ tag = "minimized", window = w })); '
            'hl.dispatch(hl.dsp.window.move({ workspace = "special:minimized", follow = false })) end',
            "movetoworkspacesilent special:minimized")
    elif cmd == "restore":
        lua('hl.dispatch(hl.dsp.window.move({ workspace = hl.get_active_workspace(), window = "tag:minimized" })); '
            'hl.dispatch(hl.dsp.window.clear_tags({ window = "tag:minimized" }))')
    elif cmd == "restore-window" and len(argv) > 2:
        a = addr(argv[2])
        ws = active_workspace_id()
        lua('hl.dispatch(hl.dsp.window.move({ workspace = hl.get_active_workspace(), window = "address:%s" })); '
            'hl.dispatch(hl.dsp.window.clear_tags({ window = "address:%s" }))' % (a, a),
            "movetoworkspacesilent %d,address:%s" % (ws, a))
        run(["hyprctl", "dispatch", "focuswindow address:%s" % a])
    else:
        print(__doc__)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
