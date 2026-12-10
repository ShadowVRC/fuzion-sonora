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

## Test #2 (2026-12-09): plasmashell aborted, root cause, and the fix

### What happened
Switching to the Plasma session, the kill-and-relaunch logic in the old
`arcos-session-plasma` did swap out the stock `plasmashell`, but the replacement
(`plasmashell --shell org.arcos.shell`) aborted with `SIGABRT` almost immediately.
`coredumpctl`'s stack trace showed the crash happening inside Qt's own startup path —
`QApplicationPrivate::init` → `QGuiApplicationPrivate::init` →
`QGuiApplicationPrivate::createEventDispatcher` → `QMessageLogger::fatal` → `abort()` —
i.e. a `qFatal()` deep inside Qt's platform-plugin initialization, before any of our QML
(or even `main.qml`'s own `console.log`) would have had a chance to run. That matches
what the crash looked like from outside: no `plasmashell` process left at all
(`pgrep -a plasmashell` found nothing), not a shell that loaded and then showed nothing.

### Root cause
This is the signature of Qt's "no Qt platform plugin could be initialized" fatal error —
it happens when a Qt GUI app can't set up its windowing-system backend (here, the Wayland
QPA plugin), and the two things that control that are the `WAYLAND_DISPLAY` and
`QT_QPA_PLATFORM` environment variables.

The old `arcos-session-plasma` forked its kill-and-relaunch logic (`swap_shell &`) as a
plain background shell job *before* the script's final `exec /usr/bin/startplasma-wayland`
— and that background job's environment was frozen at whatever the script had exported up
to that point, which did **not** include `WAYLAND_DISPLAY` or `QT_QPA_PLATFORM`, because
those only get set up once `startplasma-wayland` itself actually starts the compositor.

Critically, this isn't a simple "set the var earlier" fix, because of how Plasma 6
actually works: Plasma 6 moved session startup to systemd user units ("Plasma systemd
boot"), where `plasmashell` runs as the `plasma-plasmashell.service` unit, part of
`plasma-workspace.target`. Components started this way get `WAYLAND_DISPLAY` and friends
via `dbus-update-activation-environment` pushing them into the **systemd --user manager's
own environment block** — not through ordinary Unix parent-to-child inheritance. A
plasmashell process we launch ourselves as a raw forked background job, however it's
timed, is outside that path entirely and will never see those variables that way. This
matches a real, publicly filed KDE bug (`bugs.kde.org` #505529, "The handling of
environment variables of startplasma-wayland is broken") describing exactly this
mechanism. The stock `plasmashell` worked because *it* was started by `ksmserver`/systemd
through that proper path; ours wasn't.

### The fix
Stop launching `plasmashell` ourselves entirely. Instead, override the *real*
`plasma-plasmashell.service` systemd unit's `ExecStart=` with a drop-in, so systemd
starts ArcShell's `plasmashell --shell org.arcos.shell` through the exact same,
correctly-populated environment path the stock shell already uses successfully:

- `session/plasma-plasmashell-arcshell.conf` — the drop-in (`ExecStart=` cleared, then
  reset to run a small wrapper script).
- `session/arcos-plasmashell-wrapper` — the wrapper: logs `WAYLAND_DISPLAY`,
  `QT_QPA_PLATFORM`, and the other session-relevant variables to
  `~/.cache/arcos/plasmashell-arcshell.log` before `exec`-ing the real `plasmashell`. This
  is the "useful startup diagnostics" ask — if this ever fails again, that log shows
  exactly what environment plasmashell actually saw, instead of needing another
  `coredumpctl` session to find out.
- `session/arcos-session-plasma` — rewritten to do nothing but set a couple of session
  variables, apply the theme, and `exec startplasma-wayland` like a completely normal
  Plasma session. It no longer touches `plasmashell` at all.
- `session/arcos-switch-session` — rewritten to install the drop-in into liveuser's own
  `~/.config/systemd/user/plasma-plasmashell.service.d/` only when switching to `plasma`,
  and remove it for every other target, specifically so it can't leak into the new
  recovery session below.
- `session/arcos-sonora-plasma-recovery.desktop` — a **new, third session**: completely
  vanilla `startplasma-wayland`, no ArcOS involvement at all. This is the "stock Plasma
  recovery session" the brief asked for, which didn't actually exist yet before this
  round — useful on its own as a way to confirm Wayland/KWin itself is fine on a given
  machine, independent of anything ArcShell-related.
- `config-seed/plasmashellrc` — **deleted**. It was already flagged last round as an
  unverified guess at a config key; now that there's a confirmed working mechanism, it's
  not just unused but actively worth removing, because if that guessed key had turned out
  to be real, leaving it in place could make the new recovery session load ArcShell too —
  exactly the failure mode that session exists to rule out.

### What this does and doesn't fix
This should stop the crash — `plasmashell` should now start through a path proven to work
(it's the same one the stock shell already uses). It does **not** make `main.qml` create
an actual desktop view — that file is still the scaffold from Milestone 1's first round,
which only logs that it loaded. So the realistic expectation for the next test is: no
crash, `pgrep -x plasmashell` shows it running, `~/.cache/arcos/plasmashell-arcshell.log`
shows a populated environment — but the screen may still show nothing, because nothing in
`main.qml` has created a view yet. That's a separate, already-known gap, not a new one.

### One thing worth asking for
`startplasma-wayland` in this same VM already proved the real `org.kde.plasma.desktop`
shell loads correctly. Its `main.qml` (and whatever else it needs from the private shell
API) is sitting right there at
`/usr/share/plasma/shells/org.kde.plasma.desktop/contents/ui/` on a machine that's
confirmed to actually run this Plasma version — a far better source than anything I can
reconstruct from training memory. If you can grab that directory (zip it, or just `cat`
`main.qml` and whatever it pulls in) and send it over, that directly unblocks writing a
real, non-guessed `main.qml` for ArcShell instead of another scaffold.

## Known limitations / open risks

1. **`main.qml` still doesn't create a desktop view** (see above) — the next real blocker
   once the crash fix is confirmed.
2. **`Desktop.qml`'s shell-command execution is stubbed, not implemented** — it needs
   `org.kde.plasma5support`'s real QML type name confirmed first.
3. **The CMake build has still never actually run** in this environment. Package names
   are now checked against the Arch package database, but `plasma_install_package`'s
   argument order and `KDEInstallDirs6`/`KDECMakeSettings` haven't had a real CI pass yet.
4. **The systemd drop-in mechanism is new this round and unverified by an actual boot.**
   It's built on a documented, real Plasma 6 architecture (unlike the previous
   kill-and-relaunch guess), but "plasmashell still registers as `org.kde.plasmashell` on
   D-Bus regardless of which shell it's loading" is an assumption worth watching for in
   `systemctl --user status plasma-plasmashell.service` if anything looks like it's
   stuck rather than crashed.
5. **The recovery session's isolation from the drop-in depends on using
   `arcos-switch-session`.** If a session is ever picked directly from SDDM's own login
   screen instead of through that script, the drop-in's on-disk state won't be synced to
   match — see `PLASMA-TESTING.md`.
6. Nothing about running applications, the taskbar, or the launcher is implemented yet —
   intentionally, per the incremental-rollout instruction.

## Recommended next milestone

Confirm the crash is actually fixed (no `coredumpctl` entry, `plasmashell` stays running,
`plasmashell-arcshell.log` shows a sane environment). Once that's solid, the real
`main.qml`/`Desktop.qml` reference material requested above is what unblocks an actual
visible desktop — that's still squarely "Milestone 1: minimal desktop foundation," not the
taskbar/launcher milestone, which stays on hold until there's something visible to build a
taskbar on top of.
