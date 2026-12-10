# Testing ArcShell-on-Plasma in UTM

Covers the Plasma-related sessions added by this project. For general ISO testing (the
existing Hyprland/MacShell desktop), nothing here changes `VM-TESTING.md`.

There are now three sessions, selectable from SDDM or via `arcos-switch-session`:
- **ArcOS Sonora** (`hyprland`) — the original, default, autologin Hyprland/MacShell session.
- **ArcOS Sonora (Plasma, in development)** (`plasma`) — Plasma 6/KWin with ArcShell.
- **ArcOS Sonora (Plasma recovery — stock desktop)** (`plasma-recovery`) — completely
  unmodified Plasma 6, no ArcOS involvement. New this round; use it to confirm Wayland/KWin
  itself works on a given machine, independent of anything ArcShell-related.

## UTM setup
Same VM you already use for Hyprland testing works — these sessions reuse the same ISO.
Take a snapshot after a clean boot before switching sessions, so a bad test run is one
click to undo.

## Step 1 — confirm the package itself, before touching the session
Boot the ISO, log in normally (lands in Hyprland). Open a terminal and run:

    kpackagetool6 --type Plasma/Shell --show /usr/share/plasma/shells/org.arcos.shell

If this errors about `metadata.json`, that's independent of everything else and the first
thing to fix. If it prints the package's name/description, the package itself is fine.

## Step 2 (recommended) — confirm stock Plasma boots at all
Before testing ArcShell again, it's worth isolating "does Plasma/KWin work on this VM at
all" from "does ArcShell specifically work":

    sudo arcos-switch-session plasma-recovery

This boots a totally vanilla Plasma desktop — no ArcOS code runs here at all. If this
doesn't work either, the problem is below ArcShell entirely (graphics/Wayland/KWin on this
VM), not something in this repo.

## Step 3 — switch to the ArcShell-on-Plasma session

    sudo arcos-switch-session plasma

This installs the systemd drop-in that makes `plasmashell` load ArcShell, then restarts
SDDM into the `arcos-sonora-plasma` session. Expect one of:
- A Plasma/KWin desktop appears (even blank — see Step 4 for why that's still expected
  right now).
- A crash back to SDDM's login screen, or a hang.

## Step 4 — read the logs
From a TTY (Ctrl+Alt+F3, `liveuser` / `arcos`) if the graphical session is unusable, or a
terminal if it isn't:

    cat ~/.cache/arcos/shell-plasma.log           # what the session script itself did
    cat ~/.cache/arcos/plasmashell-arcshell.log   # the environment plasmashell actually saw
    pgrep -a plasmashell                          # is it even still running?
    systemctl --user status plasma-plasmashell.service
    coredumpctl list plasmashell                  # only if it crashed again

Right now, **a plain blank screen with no crash is the expected outcome** — `main.qml`
doesn't create a desktop view yet (see `PLASMA-MILESTONE-1.md`). What matters is whether
`plasmashell` is alive and crash-free; send me all of the above either way, that's what
determines the next step.

## Step 5 — go back to Hyprland

    sudo arcos-switch-session hyprland

This also removes the ArcShell systemd drop-in, so it won't carry over if you later pick
`plasma-recovery` directly.

## If SDDM itself won't let you log in after switching
Ctrl+Alt+F3, log in as `liveuser` / `arcos`, run `sudo arcos-switch-session hyprland` —
doesn't need a graphical session.

## One gotcha worth knowing
`arcos-switch-session` is what keeps the ArcShell systemd drop-in in sync with which
session is active. If you ever pick a session directly from SDDM's own login/session
picker instead of running `arcos-switch-session` first, the drop-in's on-disk state won't
update to match — run `sudo arcos-switch-session <whichever you picked>` once afterward to
resync it.
