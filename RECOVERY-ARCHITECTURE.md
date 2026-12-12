# Recovery architecture decision (2026-12-10)

## Decision
ArcOS Sonora will not ship or maintain a second, stock KDE Plasma desktop as a recovery
environment — not now, during the Hyprland-to-Plasma migration, and not long-term once
ArcShell is the only desktop. The `arcos-sonora-plasma-recovery` session added in the
previous round is removed from the intended architecture (see "What this changes in the
repo" below).

## Current state, during the Plasma migration
- **ArcShell is the desktop being built and tested** — the `arcos-sonora-plasma` session.
- **Hyprland/MacShell remains the fallback**, unchanged, default autologin session. This
  is not affected by this decision.
- **TTY access** (Ctrl+Alt+F3 etc.) remains available for emergency troubleshooting, as
  it always has been.

## Long-term: ArcOS Recovery Environment (approved direction, not yet implemented)
Once ArcShell is the only desktop, its replacement for "something to fall back on when the
installed desktop is broken" is a dedicated, independent recovery environment — not a
second copy of whatever desktop ArcOS normally runs. Approved capabilities:

1. **Reinstall ArcOS** — download the latest verified stable release from the official
   release source, verify its integrity, guided reinstall.
2. **Repair ArcOS** — diagnose/repair system files, packages, boot configuration, other
   essential components.
3. **File Manager** — browse installed system drives, recover personal files.
4. **Terminal** — administrative access for advanced troubleshooting, including the
   installed system's files and configuration.
5. **Restart** — return to normal ArcOS startup.

Requirements:
- Boots independently of ArcShell, Plasma, and KWin.
- Usable when the installed graphical desktop is completely broken.
- Can mount and inspect the installed ArcOS system.
- Reinstallation has safeguards against accidental data loss.
- Downloads are verified before installation.
- Eventually carries ArcOS branding and visual identity.

**This is approved as the long-term direction, not a task to implement now.** Nothing in
this round builds any part of it — this document exists so the decision is recorded
before it's forgotten, per the instruction that prompted it.

## What this changes in the repo (this round)
- `session/arcos-sonora-plasma-recovery.desktop` — **removed**. Delete this from the repo.
- `session/arcos-switch-session` — simplified back to a plain `hyprland|plasma` switch
  (no third option, no systemd drop-in management — see `PLASMA-MILESTONE-1.md`, "Test #3"
  for why the drop-in is now handled differently regardless of this decision).
- `PLASMA-TESTING.md` — updated to drop all recovery-session steps.
- Nothing about Hyprland changes.
