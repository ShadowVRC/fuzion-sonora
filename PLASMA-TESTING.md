# Testing ArcShell-on-Plasma in UTM

Two sessions now (the stock-Plasma recovery session from the previous round is gone —
see `RECOVERY-ARCHITECTURE.md`):
- **ArcOS Sonora** (`hyprland`) — the original, default, autologin Hyprland/MacShell session.
- **ArcOS Sonora (Plasma, in development)** (`plasma`) — Plasma 6/KWin with ArcShell.

## UTM setup
Same VM you already use for Hyprland testing. Take a snapshot after a clean boot before
switching sessions, so a bad test run is one click to undo.

## Step 1 — confirm the package itself
Boot the ISO, log in normally (lands in Hyprland). Open a terminal:

    kpackagetool6 --type Plasma/Shell --show /usr/share/plasma/shells/org.arcos.shell

If this errors about `metadata.json`, that's independent of everything else. If it prints
the package's name/description, it's fine — this isn't new, just worth re-confirming after
any ISO rebuild.

## Step 2 — confirm the drop-in actually landed (new, do this BEFORE switching sessions)
Still in Hyprland:

    cat ~/.config/systemd/user/plasma-plasmashell.service.d/arcos-shell.conf

You should see the `ExecStart=` / `ExecStart=/usr/local/bin/arcos-plasmashell-wrapper`
lines. **If this file is missing, stop here and tell me** — it means the skel-seeding in
`plasma.sh` didn't work, and switching sessions will just reproduce Test #3's failure
(stock `plasmashell` with no override, exactly what the screenshot showed).

## Step 3 — switch to the ArcShell-on-Plasma session

    sudo arcos-switch-session plasma

Watch the output — this version actually tells you if something failed (it used to go
silent and restart SDDM regardless). If it prints an ERROR line, SDDM is deliberately NOT
restarted; read the error rather than rebooting into the same broken state.

## Step 4 — read the logs
If SDDM did restart, Ctrl+Alt+F3 (liveuser / arcos) if the graphical session is unusable,
or a terminal if it isn't:

    cat ~/.cache/arcos/shell-plasma.log           # did arcos-session-plasma even start?
    cat ~/.cache/arcos/plasmashell-arcshell.log   # env vars + plasmashell's OWN output now
    pgrep -a plasmashell
    systemctl --user status plasma-plasmashell.service
    journalctl --user -u plasma-plasmashell.service -b --no-pager | tail -60
    coredumpctl list plasmashell

`plasmashell-arcshell.log` now captures plasmashell's own stdout/stderr (QML errors,
"could not load shell" messages, Qt warnings), not just the environment dump from before —
if it crashes or exits again, this file should actually say why. Send me all of the above
either way, not just the ones that look like errors — a log that's present and clean is as
useful as one with an error in it.

**A still-blank screen with no crash is expected for now** — `main.qml` doesn't create a
desktop view yet (see `PLASMA-MILESTONE-1.md`). What matters at this stage is whether
`plasmashell` stays running and what its log says, not whether anything is visible.

## Step 5 — go back to Hyprland

    sudo arcos-switch-session hyprland

## If SDDM itself won't let you log in after switching
Ctrl+Alt+F3, log in as `liveuser` / `arcos`, run `sudo arcos-switch-session hyprland` —
doesn't need a graphical session. Also check `/var/log/arcos-switch-session.log`, which
now keeps a persistent record even if the terminal that ran the command gets closed by the
SDDM restart before you can read its output.
