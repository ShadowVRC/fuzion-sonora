# Testing ArcShell-on-Plasma (Milestone 1) in UTM

This covers only the new, non-default Plasma session added in this round. For general ISO
testing (the existing Hyprland/MacShell desktop), nothing here changes `VM-TESTING.md`.

## UTM setup
Same VM you already use for Hyprland testing works — this session reuses the same ISO.
If you're starting fresh: Apple Virtualization or QEMU backend, Linux guest, EFI boot,
4 CPUs / 8 GB RAM, and whatever display/3D settings already get you a working Hyprland
boot, since KWin's Wayland backend has similar GPU-acceleration needs. Take a snapshot
after a clean boot before switching sessions, so a bad test run is one click to undo.

## Step 1 — confirm the package itself, before touching the session
Boot the ISO, log in normally (you'll land in Hyprland, unchanged). Open a terminal and
run:

    kpackagetool6 --type Plasma/Shell --show /usr/share/plasma/shells/org.arcos.shell

- If this errors with something about `metadata.json`, that's the first and easiest thing
  to fix — it's independent of the session, KWin, or anything else.
- If it prints back the package's name/description, `metadata.json` is at least
  structurally valid. That doesn't yet confirm `main.qml` will work, just that the package
  is recognized.

## Step 2 — switch the session
Still inside Hyprland, in a terminal:

    sudo arcos-switch-session plasma

This restarts SDDM, which will autolog into the new `arcos-sonora-plasma` session instead.
Expect one of:
- A Plasma/KWin desktop appears (even a broken/blank one — that already tells you a lot).
- A crash back to SDDM's login screen or a black screen that hangs.
- Nothing visibly different (most likely cause: `arcos-session-plasma`'s shell-swap logic
  never found `plasmashell` running — check the log below).

## Step 3 — read the log
From a TTY (Ctrl+Alt+F3, log in as `liveuser`, password `arcos`) if the graphical session
is unusable, or from a terminal if it isn't:

    cat ~/.cache/arcos/shell-plasma.log

This is where `arcos-session-plasma` logs what it saw `plasmashell` doing and whether the
swap to `org.arcos.shell` happened. Send me this file's contents along with what you saw
on screen — that's the single most useful piece of information for fixing Milestone 1's
flagged unknowns (see `PLASMA-MILESTONE-1.md`, "Known limitations").

## Step 4 — go back to Hyprland
From a TTY or a working terminal in whatever session you're in:

    sudo arcos-switch-session hyprland

This restores the original autologin default. Nothing about the Hyprland session itself
was ever modified, so this should be an exact return to how things were before Step 2.

## If SDDM itself won't let you log in after switching
Use the Ctrl+Alt+F3 TTY, log in as `liveuser` / `arcos`, and run
`sudo arcos-switch-session hyprland` there — this doesn't require a graphical session.
