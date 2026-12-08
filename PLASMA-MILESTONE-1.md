# ArcOS Sonora on Plasma — Milestone 1: session + minimal desktop foundation

Nothing in this round has been compiled, booted, or run. This environment has no network
access and no Qt6/KF6/KWin development packages, so none of the real verification steps
(building the KPackage, loading it in plasmashell, booting the session) could be performed
here. Everything below is written to be checked on your own machine, with exact commands,
rather than asserted as working.

The existing Hyprland/MacShell implementation (desktop.sh, every `arcos-*` script, the
Quickshell `arcshell/` package) is untouched. This round only adds files and appends a
few lines; it doesn't delete or rewrite anything from that stack. Plasma ships as a
second, non-default session you opt into with `arcos-switch-session plasma` — Hyprland
stays the autologin default until ArcShell-on-Plasma is actually validated.

## Repository audit (recap)

`main` and `poc/plasma-shell-1` are identical — there was no Plasma code anywhere in the
repo before this round, despite the branch name. Everything here is new.

## What this milestone covers, and what it deliberately doesn't

In scope: get a Plasma 6/KWin Wayland session to boot at all, with a shell package that
loads, ArcOS's colour tokens and wallpapers wired into Plasma's own theming mechanisms.
No taskbar, no launcher, no window-list integration yet — per the brief, those are next.

## Status of every piece

| Component | Status | Confidence |
|---|---|---|
| `packaging/arcshell/metadata.json` | Implemented | High — standard, stable KPackage JSON schema |
| `packaging/CMakeLists.txt`, `packaging/arcshell/CMakeLists.txt` | Implemented | Medium — mirrors plasma-workspace's own pattern for `org.kde.plasma.desktop`; not run through cmake |
| `packaging/arcshell/contents/ui/Theme.qml` | Implemented | High — standard Qt6/QML APIs only (`Qt.labs.platform`, `XMLHttpRequest`), no private imports. Independently testable with a plain `qml6` runtime, no Plasma needed |
| `packaging/arcshell/contents/ui/main.qml` | **Scaffold only** | Low — depends on plasmashell's private per-screen view API, which I can't load/verify here. File explains exactly what to diff it against on your machine |
| `packaging/arcshell/contents/ui/Desktop.qml` | Partial | Menu structure/actions: high confidence, ported 1:1 from the Quickshell version. `runShell`/`runCmd`: stubs — need confirming `org.kde.plasma5support`'s exact QML type before wiring |
| `color-schemes/ArcOSDark.colors`, `ArcOSLight.colors` | Implemented | High — standard KDE `.colors` INI format, values are direct hex→RGB conversions of the existing ArcOS tokens. Two supplementary colours (success/visited-link) aren't part of the stated ArcOS token set — flagging for design sign-off, not blocking |
| `session/arcos-sonora-plasma.desktop` | Implemented | High — standard Wayland session `.desktop` |
| `session/arcos-session-plasma` | **Flagged workaround** | Medium — session bootstrap is entirely the stock `startplasma-wayland`; the kill-and-relaunch to select `org.arcos.shell` is a stopgap, not a confirmed-correct mechanism (see the file's own header) |
| `session/arcos-switch-session` | Implemented | High — plain `sed` on a file `build.sh` already generates |
| `config-seed/plasmashellrc` | **Unverified fallback** | Low — best-guess config key; the session doesn't depend on it being right, see its header |
| `plasma.sh` | Implemented, unexercised | Medium — ordinary pacman/cmake/install/sed, same style as `desktop.sh`, but the cmake build step has never run |

## Changed files

**New:**
- `packaging/arcshell/metadata.json`
- `packaging/CMakeLists.txt`
- `packaging/arcshell/CMakeLists.txt`
- `packaging/arcshell/contents/ui/Theme.qml`
- `packaging/arcshell/contents/ui/main.qml`
- `packaging/arcshell/contents/ui/Desktop.qml`
- `color-schemes/ArcOSDark.colors`
- `color-schemes/ArcOSLight.colors`
- `session/arcos-sonora-plasma.desktop`
- `session/arcos-session-plasma`
- `session/arcos-switch-session`
- `config-seed/plasmashellrc`
- `plasma.sh`
- `PLASMA-MILESTONE-1.md` (this file)
- `PLASMA-TESTING.md`

**Modified:**
- `build.sh` — one addition, right after `source "$HERE/desktop.sh"`:
  ```bash
  source "$HERE/desktop.sh"

  # ArcShell on Plasma — Milestone 1 (additive; does not replace the session above)
  source "$HERE/plasma.sh"
  ```
- `CHANGES.md` — one line appended pointing at this file, so the existing Hyprland change
  report isn't mixed with an unrelated stack.

**Untouched:** `desktop.sh`, `packages.txt`, `arcos_common.py`, `arcos_ui.py`,
`arcos_settings.py`, `arcos_winbar.py`, `arcos_icons.py`, `arcos_win.py`,
`arcos_wintest.py`, the whole `arcshell/` Quickshell package, the Fuzion Windows
compatibility system (`fuzion-run`, `compat.db`, `unsupported.db`).

## Build instructions

Run `build.sh` as before (inside the Arch Linux CI container it already expects). The one
new step is `plasma.sh`, sourced right after `desktop.sh`. If the KPackage build step fails
in CI (most likely cause: a package name in the `add_packages` list at the top of
`plasma.sh` not matching what's actually in the Arch repos, or `plasma_install_package`'s
real signature differing from what's written in `packaging/arcshell/CMakeLists.txt`),
`plasma.sh` falls back to copying the package source onto the image as-is, so the ISO
still builds — but ArcShell won't load until that's fixed.

## Testing locally (UTM)

See `PLASMA-TESTING.md` for exact, step-by-step instructions. Short version: boot the ISO
as you already do for Hyprland, open a terminal, run `sudo arcos-switch-session plasma`,
and watch `~/.cache/arcos/shell-plasma.log` after the session restarts. The single most
useful first command to run — independent of whether the session boots at all — is:

```
kpackagetool6 --type Plasma/Shell --show /usr/share/plasma/shells/org.arcos.shell
```

That tells you, in isolation, whether `metadata.json` is even valid, before anything else
in this chain gets a chance to go wrong.

## Known limitations / open risks

1. **`main.qml` doesn't actually create a desktop view.** This is explained in the file
   itself: the per-screen view API is private to plasmashell and I have no way to confirm
   its shape from here. The fix is mechanical (diff against your installed
   `org.kde.plasma.desktop`'s own `main.qml`), just not something I can do blind.
2. **The shell-selection mechanism (`arcos-session-plasma`'s kill-and-relaunch, plus the
   `plasmashellrc` fallback) is the biggest unknown in the whole milestone.** If Plasma 6
   turns out to have a cleaner supported switch (several distros that ship alternate
   shells do this via their own copy of the session script rather than a runtime swap),
   that's the first thing to replace once you can see what actually happens on a real
   boot.
3. **`Desktop.qml`'s shell-command execution is stubbed, not implemented** — it needs
   `org.kde.plasma5support`'s real QML type name confirmed first.
4. **The CMake build has never run.** Package names, `plasma_install_package`'s argument
   order, and `KDEInstallDirs6`/`KDECMakeSettings` all need their first real test in CI.
5. Nothing about running applications, the taskbar, or the launcher is implemented yet —
   intentionally, per the incremental-rollout instruction.

## Recommended next milestone

Once a boot attempt confirms (a) the shell package loads via `kpackagetool6` and (b) what
actually happens when `arcos-session-plasma` tries to swap shells, fix whichever of the
two flagged mechanisms above turned out wrong, then move on to the floating taskbar and
running-application integration — which is where KWin's own window-management APIs
(reused, not replaced) come in.
