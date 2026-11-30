#!/usr/bin/env python3
"""arcos-wintest - runs window-management checks against the REAL Hyprland session it is started in.

   arcos-wintest            run everything, write a report and screenshots to ~/arcos-wintest/
   arcos-wintest --serve    afterwards, serve that folder on http://localhost:8000 (to copy it out of a VM)

Run it from a terminal INSIDE the ArcOS session (it needs HYPRLAND_INSTANCE_SIGNATURE). Nothing here is
mocked: it opens real "foot" terminal windows, drives them with arcos-win and hyprctl, and checks what
Hyprland itself reports (`hyprctl clients -j`). Things only a person can do (clicking title-bar buttons,
menus, drag-snapping) are NOT automated; see VM-TESTING.md for that checklist.
"""
import os
import platform
import shutil
import subprocess
import sys
import time

sys.path.insert(0, "/usr/local/lib/arcos")
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
os.environ.pop("ARCOS_HYPRCTL", None)         # never use a fake hyprctl here
import arcos_win as W  # noqa: E402

OUT = os.path.expanduser("~/arcos-wintest")
MIN = W.MINIMIZED_WS
results = []
procs = []
shots = 0


def check(name, ok, detail=""):
    results.append((name, bool(ok), detail))
    print("%s  %s  %s" % ("PASS" if ok else "FAIL", name, detail))
    return ok


def wait(fn, timeout=3.0):
    return W.wait_for(fn, timeout)


def shot(label):
    global shots
    if not shutil.which("grim"):
        return
    shots += 1
    subprocess.run(["grim", os.path.join(OUT, "%02d-%s.png" % (shots, label))], timeout=10)


def spawn(title):
    p = subprocess.Popen(["foot", "-T", title, "sleep", "3600"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    procs.append(p)
    box = {}

    def seen():
        for c in W.clients():
            if c.get("title") == title:
                box["c"] = c
                return True
        return False
    if not wait(seen, 8):
        check("open window " + title, False, "window did not appear (is foot installed?)")
        return None
    c = box["c"]
    return {"addr": W.addr(c["address"]), "pid": c.get("pid"), "title": title}


def cur(w):
    return W.find(w["addr"])


def active_ws():
    return (W.hjson("activeworkspace") or {}).get("id")


def ws_of(w):
    c = cur(w)
    return (c.get("workspace") or {}).get("id") if c else None


def state_has(w):
    return w["addr"] in W.load_state()["max"]


def area_for(w):
    c = cur(w)
    return W.work_area(c) if c else None


def is_maximized(w):
    c, a = cur(w), area_for(w)
    return bool(c and a and W.near(W.box(c), a, 8))


def test_minimize_restore(w):
    for i in range(1, 6):
        W.minimize_window(w["addr"])
        check("minimize #%d hides the window (workspace %s)" % (i, MIN), wait(lambda: W.ws_name(cur(w) or {}) == MIN),
              "now on %s" % ((cur(w) or {}).get("workspace")))
        check("minimize #%d keeps the app running" % i, cur(w) is not None and _alive(w["pid"]))
        if i == 1:
            shot("minimized")
        W.restore_window(w["addr"])
        check("restore #%d returns to the active workspace" % i,
              wait(lambda: W.ws_name(cur(w) or {}) != MIN and ws_of(w) == active_ws()),
              "window ws=%s active ws=%s" % (ws_of(w), active_ws()))
        check("restore #%d focuses the window" % i, wait(lambda: W.addr((W.active() or {}).get("address", "0")) == w["addr"]))


def _alive(pid):
    try:
        os.kill(int(pid), 0)
        return True
    except (OSError, TypeError, ValueError):
        return False


def test_maximize(w):
    orig = W.box(cur(w))
    for i in range(1, 4):
        W.toggle_maximize(w["addr"])
        check("maximize #%d fills the work area (screen minus taskbar)" % i, wait(lambda: is_maximized(w)),
              "box %s area %s" % (W.box(cur(w)), area_for(w)))
        if i == 1:
            shot("maximized")
        W.toggle_maximize(w["addr"])
        ok = wait(lambda: W.near(W.box(cur(w)), orig, 4))
        check("restore #%d returns the original size and position" % i, ok, "box %s expected %s" % (W.box(cur(w)), orig))


def test_minimize_maximized(w):
    orig = W.box(cur(w))
    W.toggle_maximize(w["addr"])
    wait(lambda: is_maximized(w))
    W.minimize_window(w["addr"])
    check("a maximized window can be minimized", wait(lambda: W.ws_name(cur(w) or {}) == MIN))
    check("minimizing does not forget the saved size", state_has(w))
    W.restore_window(w["addr"])
    check("restoring a minimized maximized window keeps it maximized", wait(lambda: is_maximized(w)), "box %s" % W.box(cur(w)))
    W.toggle_maximize(w["addr"])
    check("and it still restores to the original box afterwards", wait(lambda: W.near(W.box(cur(w)), orig, 4)))


def test_multi(ws):
    a, b = ws[0], ws[1]
    W.toggle_maximize(a["addr"])
    W.toggle_maximize(b["addr"])
    time.sleep(0.6)
    check("two windows can be maximized on one workspace", is_maximized(a) and is_maximized(b))
    c = spawn("wintest-extra")
    if c:
        time.sleep(1.0)
        check("opening another window does not un-maximize the others", is_maximized(a) and is_maximized(b))
        shot("multi")
        W.minimize_window(c["addr"])
        W.restore_window(c["addr"])
        check("focus moves to the restored window", wait(lambda: W.addr((W.active() or {}).get("address", "0")) == c["addr"]))
        kill(c)
    for x in (a, b):
        if state_has(x):
            W.toggle_maximize(x["addr"])
    time.sleep(0.4)


def test_native_request(w):
    """Put the window into Hyprland's own maximized state, as an app's Maximise button does."""
    orig = W.box(cur(w))
    sel = "address:" + w["addr"]
    ok, out = W.lua('hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "set", window = "%s" }))' % sel)
    if not ok:
        W.dispatch("focuswindow " + sel)
        ok, out = W.dispatch("fullscreen 1")
    check("test setup: put the window in Hyprland maximized state", wait(lambda: (cur(w) or {}).get("fullscreen") == 1 or is_maximized(w), 2), out[:80])
    check("daemon turns Hyprland's maximize into a work-area maximize",
          wait(lambda: is_maximized(w) and (cur(w) or {}).get("fullscreen") != 1 and state_has(w), 4),
          "fullscreen=%s state saved=%s (is `arcos-win daemon` running? see win.log)" % ((cur(w) or {}).get("fullscreen"), state_has(w)))
    ok, out = W.lua('hl.dispatch(hl.dsp.window.fullscreen({ mode = "maximized", action = "set", window = "%s" }))' % sel)
    if not ok:
        W.dispatch("fullscreen 1")
    check("the same request again restores the original box",
          wait(lambda: W.near(W.box(cur(w)), orig, 6) and not state_has(w), 4), "box %s expected %s" % (W.box(cur(w)), orig))


def test_manual_move(w):
    W.toggle_maximize(w["addr"])
    wait(lambda: is_maximized(w))
    W.dispatch("resizewindowpixel exact 600 400,address:" + w["addr"])
    W.dispatch("movewindowpixel exact 300 200,address:" + w["addr"])
    check("moving or resizing by hand makes the daemon forget the maximized state", wait(lambda: not state_has(w), 4),
          "(needs `arcos-win daemon` running)")


def test_workspaces(a, b):
    W.dispatch("movetoworkspacesilent 2,address:" + a["addr"])
    check("window can be moved to workspace 2", wait(lambda: ws_of(a) == 2), "ws=%s" % ws_of(a))
    W.dispatch("workspace 2")
    time.sleep(0.4)
    W.minimize_window(a["addr"])
    W.restore_window(a["addr"])
    check("minimize + restore on workspace 2 lands on workspace 2", wait(lambda: ws_of(a) == 2 and active_ws() == 2),
          "ws=%s active=%s" % (ws_of(a), active_ws()))
    W.dispatch("workspace 1")
    time.sleep(0.4)
    W.minimize_window(b["addr"])
    W.dispatch("workspace 2")
    time.sleep(0.4)
    W.restore_window(b["addr"])
    check("a window minimized on workspace 1 restores onto the workspace you are on", wait(lambda: ws_of(b) == 2),
          "ws=%s" % ws_of(b))
    shot("workspace2")
    W.dispatch("movetoworkspacesilent 1,address:" + a["addr"])
    W.dispatch("movetoworkspacesilent 1,address:" + b["addr"])
    W.dispatch("workspace 1")


def kill(w):
    try:
        os.kill(int(w["pid"]), 15)
    except (OSError, TypeError, ValueError):
        pass


def test_close(a, b):
    W.minimize_window(a["addr"])
    wait(lambda: W.ws_name(cur(a) or {}) == MIN)
    kill(a)
    check("closing a minimized window removes it", wait(lambda: cur(a) is None, 4))
    W.toggle_maximize(b["addr"])
    wait(lambda: is_maximized(b))
    kill(b)
    check("closing a maximized window removes it", wait(lambda: cur(b) is None, 4))
    check("saved sizes of closed windows are dropped", wait(lambda: not state_has(b) and not state_has(a), 4),
          "(needs `arcos-win daemon` running)")


def collect():
    lines = []
    def sh(cmd):
        try:
            return subprocess.run(cmd, capture_output=True, text=True, timeout=8).stdout.strip()
        except Exception as e:  # noqa: BLE001
            return str(e)
    lines.append("## Environment")
    lines.append("- virtualisation: %s" % (sh(["systemd-detect-virt"]) or "none"))
    lines.append("- kernel: %s, python %s" % (platform.release(), platform.python_version()))
    lines.append("- hyprctl version: %s" % " | ".join(sh(["hyprctl", "version"]).splitlines()[:2]))
    lines.append("- graphics: %s" % sh(["sh", "-c", "lspci 2>/dev/null | grep -iE 'vga|3d|display' | head -2"]))
    lines.append("- daemon running: %s" % bool(sh(["pgrep", "-f", "arcos-win daemon"])))
    lines.append("")
    return lines


def main():
    if "--serve" in sys.argv:
        os.makedirs(OUT, exist_ok=True)
        print("Serving %s on http://localhost:8000 (Ctrl+C to stop)" % OUT)
        os.execvp("python3", ["python3", "-m", "http.server", "8000", "--directory", OUT])
    if not os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        print("Run this inside the ArcOS (Hyprland) session, from a terminal there.")
        return 2
    os.makedirs(OUT, exist_ok=True)
    stamp = time.strftime("%Y%m%d-%H%M%S")
    if not W.monitors():
        print("hyprctl does not answer. Is this a Hyprland session?")
        return 2
    started = time.time()
    ws = [spawn("wintest-%d" % i) for i in (1, 2, 3)]
    if not all(ws):
        return 1
    time.sleep(1.0)
    try:
        test_minimize_restore(ws[0])
        test_maximize(ws[0])
        test_minimize_maximized(ws[0])
        test_multi(ws)
        test_native_request(ws[2])
        test_manual_move(ws[1])
        test_workspaces(ws[0], ws[1])
        test_close(ws[0], ws[1])
    except Exception as e:  # noqa: BLE001
        check("test run finished without an exception", False, repr(e))
    finally:
        for w in ws:
            kill(w)
        for p in procs:
            try:
                p.terminate()
            except OSError:
                pass
    passed = sum(1 for r in results if r[1])
    rep = ["# ArcOS window-management test report", "", "Run: %s, %.0f s. **%d of %d checks passed.**" % (stamp, time.time() - started, passed, len(results)), ""]
    rep += collect()
    rep += ["## Results", "", "| Result | Check | Detail |", "|---|---|---|"]
    for name, ok, detail in results:
        rep.append("| %s | %s | %s |" % ("PASS" if ok else "**FAIL**", name, str(detail).replace("|", "/")[:160]))
    rep += ["", "## arcos-win doctor", "```"]
    try:
        rep.append(subprocess.run([sys.executable, W.__file__, "doctor"], capture_output=True, text=True, timeout=20).stdout)
    except Exception as e:  # noqa: BLE001
        rep.append(str(e))
    rep += ["```", "", "## win.log (last 120 lines)", "```"]
    try:
        with open(W.LOG, encoding="utf-8") as f:
            rep += [l.rstrip() for l in f.readlines()[-120:]]
    except OSError:
        rep.append("(no win.log)")
    rep.append("```")
    path = os.path.join(OUT, "report-%s.md" % stamp)
    with open(path, "w", encoding="utf-8") as f:
        f.write("\n".join(rep) + "\n")
    print("\n%d of %d checks passed. Report: %s\nTo copy it out of a VM: arcos-wintest --serve" % (passed, len(results), path))
    return 0 if passed == len(results) else 1


if __name__ == "__main__":
    sys.exit(main())
