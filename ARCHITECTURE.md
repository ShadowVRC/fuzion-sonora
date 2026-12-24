# ArcOS Sonora architecture (decided 2026-12-24)

- Base: Arch Linux with the stock KDE Plasma 6 Wayland session. It is the only desktop.
- Hyprland, Quickshell, ArcShell, the GTK settings app and the renamed org.arcos.shell package are discarded
  (they remain in git history).
- No recovery environment or fallback desktop for now. A TTY is the only fallback.
- Fuzion Run / Wine are unchanged.

## How the ArcOS design is added
Stock first, then replace one component at a time, keeping each change testable:
1. Colors, icons, wallpaper, no splash (done, untested)
2. Taskbar/panel
3. Launcher and search
4. Window decorations
5. Quick settings, notifications and calendar
6. Lock and login screens, Settings
