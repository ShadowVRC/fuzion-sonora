## Beta 2 fixes (2027-01-02, statically checked, not booted)

- Frosted theme stripes; boot preload and timing; Control Center sliders show the pop-up; notification pop-ups use a layer-shell window; opening and page animations; Live bar follows light/dark; login block moved to the bottom; own log-out screen; generic pack icons no longer stand in for others; installed system frozen to the build date.

## Beta 2 work (2027-01-02): built and statically checked, not yet booted

- Boot: animation keeps real time, heavy frames preloaded at 30 fps, Plymouth waits for it to end, then fades to black; lock screen fades in.
- First start: black before the setup page draws; title fades in.
- Icons: supplied pack for system apps, new folder icons.
- Dock: full-width frosted pill, new status icons and launcher glyph, Live bar (org.arcos.livebar).
- Control Center: new capsule layout, Power Mode, background apps, timer.
- Volume/brightness pop-up: ArcOS version (patches Plasma's OSD module; re-applied after updates).

> **ArcOS Sonora is also being built on KDE Plasma 6 / KWin now** (ArcShell as a Plasma shell package, replacing this Hyprland/Quickshell stack once validated). That work has its own report so it isn't mixed in with this one: see `PLASMA-MILESTONE-1.md` and `PLASMA-TESTING.md`. Nothing below this line, or anywhere in this file's history, has been touched by that work.

# ArcShell first slice: change report

Decision applied: MacShell is no longer cloned, installed, started or used. Nothing here has been
run on a real Hyprland/Quickshell system. What was checked: Python compiles, shell scripts pass
`bash -n`/`sh -n`, and `desktop.sh` was dry-run in a sandbox and produced the expected files with no
MacShell/MacLock/Thunar/Firefox references left in the generated output. The QML has NOT been loaded
by Quickshell (it is not installed here), so treat it as untested.

## New files
- `arcshell/shell.qml`: entry point; one taskbar per screen, one Arc Search window, IPC target `search` (`toggle`, `apps`, `close`).
- `arcshell/Theme.qml`: design tokens from the spec (dark/light colours, Inter, radii, spacing). Follows `~/.config/arcos/mode` and reduced motion in `ui.json`.
- `arcshell/ShellConfig.qml`: `~/.config/arcos/shell.json` (pinned apps, recent apps).
- `arcshell/Taskbar.qml`: floating rounded bottom bar. Launcher button (arcos icon), search button, pinned and running apps with running indicators, clock/date (display only).
- `arcshell/IconButton.qml`: hover/press button.
- `arcshell/ArcSearch.qml`: compact search and the app grid, sharing one app list. Keyboard navigation, Escape and outside-click close, recents.

## Changed files
- `desktop.sh`: MacShell download, Qt module scan, logo/Finder/text replacement, Dock pin patch, macbar/macdock/macshell settings removed. Added ArcShell install, a report-only load test during the build, arc logo files in `/usr/share/arcos/logo/`, `~/.config/arcos/shell.env`, interim `hyprlock.conf`. Hyprland config: ArcShell layer rules, `qs -c ArcShell` binds, Flameshot screenshot, hyprlock lock, coral border, Nautilus/Chromium defaults. `arcos-shell-start`/`arcos-diagnose`/mime defaults updated.
- `packages.txt`: added nautilus, resources, chromium, loupe, vlc, flameshot, file-roller, gnome-text-editor.
- `arcos_common.py`, `arcos_ui.py`: coral `#F28A7B` added and made the default accent; `gsettings accent-color` only for GNOME names; new `logical_height()` (fixes `arcos-ui info`); lock command is hyprlock.
- `arcos_settings.py`: removed every MacShell call; wallpaper picker is now a real file chooser; "Taskbar & Shell" page; lock page uses hyprlock; Shell shortcuts group removed; shortcut list matches real binds.
- `arcos_winbar.py`: top clearance 44 to 8 (no top panel).
- `arcos_icons.py`: icon mappings for Nautilus, Chromium, Resources.

## Removed (report)
Files/steps from the build: MacShell clone and `MacLock` copy, `qtmap.py` module scan, `apple-logo*`/`*finder*` replacements, QML text renaming, Dock QML patch, `macbar`/`macdock`/`macshell` config files, 4 MacShell layer rules, MacShell binds (spotlight, clipboard, emoji, switcher, wallpapers toggle, screenshot region/screen, settings open), `git` install, MacShell credits/licence file.
Packages removed from `packages.txt`: qt6-multimedia, qt6-multimedia-ffmpeg, qt6-5compat, ffmpeg, thunar, tumbler, firefox.
Not removed yet: gtk4-layer-shell, hyprlock, cliphist, wl-clipboard, grim, slurp, hyprpicker, wf-recorder, qt6-imageformats, pavucontrol, network-manager-applet, inotify-tools (audit later against ArcShell and Flameshot needs).

## Behaviour lost for now (no MacShell replacement yet)
Menu bar, Dock, Control Center, notifications, widgets, wallpaper picker overlay, clipboard history, emoji picker, window switcher (Alt+Tab is bound only if this Hyprland version has the action), screen lock via MacLock (hyprlock is interim and has no ArcOS logo), notification daemon. With no notification daemon, `notify-send` messages (e.g. Fuzion Run progress) will not show until Phase 3.

## Known gaps in the new slice
No tray, Control Center, calendar/notification panel, hover tooltips, right-click menus, snapping, overview, desktop icons. Arc Search is apps only (no files, clipboard, calculator, units, web, settings, actions). Super alone does not open the launcher yet. Minimised windows are restored with the existing winbar restore pill. Package names `vlc`, `resources`, `gnome-text-editor`, `flameshot` must be confirmed with `pacman -Si` before the build (mkarchiso fails on an unknown package).

## How to test (please report results back)
1. Build the ISO and read the CI log section "Load test of ArcShell" for ERROR lines.
2. Boot in the VM. Expected: wallpaper, floating taskbar at the bottom. If not, open a terminal (Ctrl+Alt+F3 login or the help window) and run: `cat ~/.cache/arcos/shell.log` and `qs -c ArcShell`.
3. Check: launcher button opens the grid; search button and Super+Space open search; type, arrows, Enter launch; Escape and outside click close; clicking an app icon opens/focuses it; clock shows; Super+L locks (password `arcos` in the live session).

## Rollback
Everything is in git: `git revert` the commit, or restore the previous `desktop.sh`, `packages.txt` and Python files from the prior commit. No user configuration is overwritten (`/etc/skel` is copied with `cp -rn`). New user files: `~/.config/arcos/shell.json` and `shell.env`; deleting them resets ArcShell to defaults.
