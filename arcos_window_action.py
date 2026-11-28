#!/usr/bin/env python3
"""ArcOS window actions for Hyprland. No GTK overlay or separate window is created."""
import subprocess
import sys

LUA = {
    "close": 'hl.dispatch(hl.dsp.window.close())',
    "maximize": 'hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "toggle" }))',
    "minimize": (
        'local w = hl.get_active_window(); if w then '
        'hl.dispatch(hl.dsp.window.tag({ tag = "minimized", window = w })); '
        'hl.dispatch(hl.dsp.window.move({ workspace = "special:minimized", follow = false })) end'
    ),
    "restore": (
        'hl.dispatch(hl.dsp.window.move({ workspace = hl.get_active_workspace(), window = "tag:minimized" })); '
        'hl.dispatch(hl.dsp.window.clear_tags({ window = "tag:minimized" }))'
    ),
}
LEGACY = {
    "close": "killactive",
    "maximize": "fullscreen 1",
    "minimize": "movetoworkspacesilent special:minimized",
    "restore": None,
}
FLAGS = {
    "--close": "close", "--minimize": "minimize",
    "--maximize": "maximize", "--restore": "restore",
}


def run(cmd):
    try:
        return subprocess.run(cmd, capture_output=True, text=True, timeout=5)
    except (OSError, subprocess.SubprocessError) as exc:
        print(f"ArcOS window action failed: {exc}", file=sys.stderr)
        return None


def act(name):
    result = run(["hyprctl", "eval", LUA[name]])
    bad = result is None or result.returncode != 0 or any(
        word in ((result.stdout or "") + (result.stderr or "")).lower()
        for word in ("error", "unknown", "invalid")
    )
    if bad and LEGACY[name]:
        fallback = run(["hyprctl", "dispatch", LEGACY[name]])
        return fallback is not None and fallback.returncode == 0
    return not bad


def main(argv=None):
    argv = sys.argv[1:] if argv is None else argv
    for flag, action in FLAGS.items():
        if flag in argv:
            return 0 if act(action) else 1
    print("Usage: arcos-window-action --close|--minimize|--maximize|--restore", file=sys.stderr)
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
