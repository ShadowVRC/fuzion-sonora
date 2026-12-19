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
| `packaging/arcshell/metadata.json` | Implemented, reference only (superseded at build time) | High schema, but as of Test #4 `plasma.sh` no longer installs this file as-is — it patches the real `org.kde.plasma.desktop` package's own `metadata.json` with equivalent `Id`/`Name`/`Description` instead. Kept here for the next milestone's CMake-built package |
| `packaging/CMakeLists.txt`, `packaging/arcshell/CMakeLists.txt` | Implemented | Medium — mirrors plasma-workspace's own pattern for `org.kde.plasma.desktop`; not run through cmake |
| `packaging/arcshell/contents/ui/Theme.qml` | Implemented | High — standard Qt6/QML APIs only (`Qt.labs.platform`, `XMLHttpRequest`), no private imports. Independently testable with a plain `qml6` runtime, no Plasma needed |
| `packaging/arcshell/contents/ui/main.qml` | **Scaffold, deferred to next milestone** | Not installed by `plasma.sh` as of Test #4 — see that section. Kept as reference for once the real per-screen view QML can be diffed against |
| `packaging/arcshell/contents/ui/Desktop.qml` | Partial | Menu structure/actions: high confidence, ported 1:1 from the Quickshell version. `runShell`/`runCmd`: stubs — need confirming `org.kde.plasma5support`'s exact QML type before wiring |
| `color-schemes/ArcOSDark.colors`, `ArcOSLight.colors` | Implemented | High — standard KDE `.colors` INI format, values are direct hex→RGB conversions of the existing ArcOS tokens. Two supplementary colours (success/visited-link) aren't part of the stated ArcOS token set — flagging for design sign-off, not blocking |
| `session/arcos-sonora-plasma.desktop` | Implemented | High — standard Wayland session `.desktop` |
| `session/arcos-session-plasma` | **Flagged workaround** | Medium — session bootstrap is entirely the stock `startplasma-wayland`; the kill-and-relaunch to select `org.arcos.shell` is a stopgap, not a confirmed-correct mechanism (see the file's own header) |
| `session/arcos-switch-session` | Implemented | High — plain `sed` on a file `build.sh` already generates |
| `config-seed/plasmashellrc` | **Unverified fallback** | Low — best-guess config key; the session doesn't depend on it being right, see its header |
| `plasma.sh` | Implemented, unexercised | Medium-High as of Test #4 — `org.arcos.shell` is now a verified copy of the real installed `org.kde.plasma.desktop` package (ground truth, not guessed QML/CMake); the metadata patch and validation steps are ordinary pacman/python3/sed, same style as `desktop.sh`, but still never run on a real Arch machine |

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

## Test #3 (2026-12-10): no crash this time, but still no override — and our own logs never appeared

### What the evidence actually shows
`systemctl --user status plasma-plasmashell.service` showed:

    Process: 1709 ExecStart=/usr/bin/plasmashell --no-respawn (code=exited, status=1/FAILURE)
    Active: failed (Result: start-limit-hit)

That `ExecStart=` is the **stock, un-overridden** command — not
`arcos-plasmashell-wrapper`, not `--shell org.arcos.shell`. And:
- `~/.cache/arcos/shell-plasma.log` — missing (this file is created unconditionally, as
  the very first thing `arcos-session-plasma` does).
- `~/.cache/arcos/plasmashell-arcshell.log` — missing (same: the wrapper script's first
  action).
- `coredumpctl list plasmashell` — no coredumps (this failure is a plain `exit(1)`, not a
  signal/crash like Test #2's `SIGABRT` — a meaningfully different failure mode).

The missing log files are the single most informative fact here: both are written
unconditionally as the first action of their respective scripts, so their total absence
means **neither script ran its own code at all** — not "ran and failed partway," but never
executed in the first place. Whatever went wrong, it's upstream of anything this repo's
Plasma-specific logic actually does.

### What I can and can't conclude from this
I don't have enough information to name a single confirmed root cause, and I'm not going
to present a guess as one. What the evidence supports is a short list of concrete,
checkable possibilities, not a verdict:

1. **The drop-in file was never written.** The previous `arcos-switch-session` ran
   `cp /usr/share/arcos/plasma-plasmashell-arcshell.conf "$DROPIN_FILE"` with no error
   checking at all (no `set -e`, no verification the copy succeeded) and immediately
   printed "Installed..." regardless of whether it actually was. If that source file
   wasn't where it expected (for any reason — a build issue, a path mismatch), the
   failure would have been silent, and any error `cp` did print to the terminal could
   easily have been lost when `systemctl restart sddm` ended that session moments later.
2. **The `sed` on the SDDM autologin config silently didn't match**, leaving the
   previously-active session selected instead of switching to Plasma at all — equally
   unchecked in the previous script.
3. **A stale `plasmashell` from an earlier attempt within the same boot was still holding
   the `org.kde.plasmashell` D-Bus name.** The unit is `Type=dbus`; a process that can't
   claim its expected bus name typically exits quickly with a plain non-zero status and no
   coredump — which matches `status=1/FAILURE` with nothing in `coredumpctl` better than a
   genuine crash would. The three rapid restarts before the start-limit hit are consistent
   with this repeating identically each time.

None of these can be confirmed from what's available — the previous scripts simply didn't
record enough to tell. That gap, not any one of the three hypotheses, is the thing this
round actually fixes first.

### The fix: remove failure points rather than keep guessing at this one
Two changes, independent of which hypothesis (if any) above was the actual cause:

**1. Make the mechanism itself more robust**, addressing the architecture decision above
at the same time: since there is no longer a second Plasma session to avoid affecting, the
systemd drop-in no longer needs to be installed/removed at runtime by
`arcos-switch-session` at all (hypothesis #1 above). It's now seeded directly into
`/etc/skel` at build time (`plasma.sh`), so it's present on disk before liveuser's very
first login, on every boot, with no copy step and no sudo/ownership juggling left to get
wrong at runtime. `arcos-switch-session` goes back to doing exactly one thing — flipping
SDDM's `Session=` line — but now actually checks that the edit took effect
(`grep` after the `sed`) and refuses to restart SDDM if it didn't (hypothesis #2), logging
to `/var/log/arcos-switch-session.log` so the result survives the terminal being closed.

**2. Make the next failure, if there is one, self-explanatory.** `arcos-plasmashell-wrapper`
previously only logged environment variables in a sub-shell block, then `exec`'d
plasmashell — which replaces the wrapper process, so plasmashell's *own* stdout/stderr
(QML errors, "could not load shell" messages) never reached our log, only the systemd
journal. It now does `exec >>"$LOG" 2>&1` once at the top before anything else, so that
redirection is inherited across the final `exec plasmashell` too — its own output lands in
the same file. It also now checks for and kills an already-running `plasmashell` before
starting (hypothesis #3) and logs when it does so.

### Changed files this round
- `session/arcos-switch-session` — simplified to `hyprland|plasma` only; explicit
  verification + persistent logging; no more drop-in management.
- `session/arcos-session-plasma` — unchanged behavior, clearer unconditional "script
  started" log line.
- `session/arcos-plasmashell-wrapper` — now captures plasmashell's own output; defensive
  stale-process check.
- `session/plasma-plasmashell-arcshell.conf` — unchanged content, seeded differently (see
  `plasma.sh`).
- `plasma.sh` — seeds the drop-in into skel; no longer installs a recovery session or a
  runtime-copied drop-in template.
- `session/arcos-sonora-plasma-recovery.desktop` — **removed** (architecture decision, see
  `RECOVERY-ARCHITECTURE.md` — this is a separate reason from the Test #3 debugging, not
  a consequence of it).
- `RECOVERY-ARCHITECTURE.md` — new, records the recovery-environment architecture decision.
- `PLASMA-TESTING.md` — rewritten for the two-session model and the new diagnostics.

### What's NOT claimed
None of this has been boot-tested — I have no way to do that here. "Implemented" is as far
as any of it goes until you run it. If the drop-in genuinely wasn't the issue, the
expanded wrapper logging should now say so directly instead of leaving another silent gap.

## Test #4 (2026-12-19): stop guessing the shell package layout

### Why this round happened
Going back over this milestone against the real, current libplasma source
(`shellpackage.cpp`) and real Plasma 6.8.4 evidence (Arch's own package file list for
`plasma-desktop`, and a real-world shell-plugin project, AeroThemePlasma, that ships and
boots on Plasma 6) turned up a structural problem in `packaging/arcshell/` that predates
Test #2/#3's session-startup bugs and is independent of them:

- libplasma's `ShellPackage` structure (the C++ code that defines what a `Plasma/Shell`
  KPackage is allowed to contain) registers directory keys `configuration`, `explorer`,
  and **`views`** — not `ui`. Two of those three are independently confirmed from a real
  user's `plasmashell` log in the wild, referencing
  `.../org.kde.plasma.desktop/contents/explorer/WidgetExplorer.qml` and
  `.../contents/configuration/PanelConfiguration.qml` — both exactly where the source
  says they should be.
- It also registers required files `contents/defaults` (default containment/toolbox INI)
  and `contents/layout.js` (the default panel layout script). **`packaging/arcshell/`
  has neither.** Without a `defaults` file telling the shell which containment plugin to
  instantiate, and without a `layout.js` to create one, there is nothing for
  `ContainmentView` to construct — this is very plausibly the real mechanism behind the
  "empty containment URLs and missing applet/plugin identifiers" from this project's
  very first Plasma attempt, before any of this repo's current files existed.
- `packaging/arcshell/contents/ui/main.qml` was already flagged, honestly, in this file's
  first round as "SCAFFOLD, UNVERIFIED" — guessing at a private, version-specific
  per-screen view API with no way to check it here. That flag was correct; the fix below
  acts on it instead of leaving it open.

### The fix: copy the real package instead of guessing its shape
`plasma.sh` no longer builds `org.arcos.shell` from the hand-authored
`packaging/arcshell/` CMake package. Instead, now that `plasma-desktop` is installed on
the real CI build machine anyway (previously framed as a "temporary Stage 0 diagnostic" —
that framing is retired; it's now the deliberate mechanism):

1. It verifies `/usr/share/plasma/shells/org.kde.plasma.desktop` actually exists on the
   build machine and **prints its real file tree and real `metadata.json` to the build
   log** — ground truth captured at build time, not assumed from any documentation here.
2. It copies that entire real, already-working package to
   `/usr/share/plasma/shells/org.arcos.shell`, then patches only `metadata.json`'s
   `KPlugin.Id`/`Name`/`Description` with a small Python script (same safe-patch style
   used elsewhere in this repo).
3. It validates the result (`Id` matches the directory name, `metadata.json` present) and
   fails the build loudly (`exit 1`) rather than silently shipping a broken package, and
   runs `kpackagetool6 --type Plasma/Shell --show org.arcos.shell` if available for an
   extra, independent structural check.

This is the same approach the real-world AeroThemePlasma shell plugin documents using
("the fastest way to make UI changes to the shell is to simply copy the default shell...
then rename it"). Because it is a byte-for-byte copy of a shell package that is already
known to boot (it's the one shipping on every stock Plasma desktop), every file role
libplasma's `ShellPackage` structure expects is guaranteed present and correctly named —
there is nothing left to guess for Milestone 1's bar (boots, shows a desktop surface,
normal KWin window management, app switching, no load errors).

### What this does NOT do
`org.arcos.shell` is now visually identical to stock Plasma — correct for this milestone,
since the ArcOS taskbar/launcher/Control Center are explicitly Phase D work, not
Milestone 1. The hand-authored `packaging/arcshell/contents/ui/{Theme,Desktop,main}.qml`
from the earlier round are kept in the repo untouched — they're the right starting point
for the next milestone, once the real `contents/views/*.qml` (or wherever this exact
point release actually puts per-screen view QML — the build log from step 1 above now
tells you, on your own machine, instead of this file guessing) can be diffed against
directly. `packaging/CMakeLists.txt` and `packaging/arcshell/CMakeLists.txt` are also
untouched, kept for that same later round; they are not invoked by `plasma.sh` this
round.

### Changed files this round
- `plasma.sh` — replaced the CMake-build step with the verified-copy step described
  above; retired the "Stage 0 TEMPORARY diagnostic" framing for the `plasma-desktop`
  dependency (now permanent/intentional).
- `PLASMA-MILESTONE-1.md` — this section.

## Test #5 (2026-12-19): first real CI run, and the mistake it caught

### What happened
The real GitHub Actions build ran Test #4's `plasma.sh`. `desktop.sh` completed normally
(ArcShell's own report-only load test printed an unrelated, pre-existing warning/error —
a Quickshell/Qt point-release mismatch and "No PanelWindow backend loaded"; not touched by
this round, not blocking the build). `plasma.sh` then failed immediately:

    ERROR: /usr/share/plasma/shells/org.kde.plasma.desktop not found after installing
    plasma-desktop. This means the Arch plasma-desktop package layout has changed, or the
    package failed to install.

### Root cause
Not a package-layout problem — a mistake in Test #4's own script. `add_packages()` (used
for `plasma-desktop` right before this check) only appends a name to `packages.x86_64`,
which `mkarchiso` installs into the **ISO's own chroot**, at the very last step of
`build.sh` — it does nothing to the CI container's own filesystem while the script is
still running. `desktop.sh` already demonstrates the correct pattern for needing a
package available *during the build itself* (`pacman -S --noconfirm --needed quickshell
...`, right before its own load test runs `qs`) — Test #4 queued `plasma-desktop` for the
ISO but never actually installed it on the build machine, so the verification step had
nothing to find. This is exactly the kind of mistake the verification step was designed
to catch, and it worked as intended: it failed loudly instead of silently falling back to
a guess.

### The fix
Added an explicit `pacman -S --noconfirm --needed plasma-desktop` in `plasma.sh`, on the
build host, immediately before the verification step — the same pattern `desktop.sh`
already uses for Quickshell. Unlike Quickshell's load test (report-only), this is fatal on
failure (`exit 1`): every later step in this script depends on a real installed copy
existing. `add_packages plasma-desktop` is kept as well, unchanged — the final ISO still
needs the package installed for its own reasons (the applet/containment plugins
`org.kde.panel.so`, `org.kde.desktopcontainment`, etc. that `org.arcos.shell`'s copied
`defaults`/`layout.js` reference live in `plasma-desktop`'s binary plugins, not in the
shell package's own QML directory, so they have to ship on the installed system
regardless of this host-side copy step).

### Changed files this round
- `plasma.sh` — added the host-side `pacman -S --noconfirm --needed plasma-desktop` step.
- `PLASMA-MILESTONE-1.md` — this section.

### Next CI run should get past this point and reach the real finding
Assuming the install succeeds, the next run's log should show the real file tree and
`metadata.json` of `org.kde.plasma.desktop` — the actual ground truth for whether it uses
`contents/views/` or something else, and whether `contents/defaults`/`contents/layout.js`
are really there. Send that log output back; it answers the open question from Test #4
directly instead of needing another round of guessing.

## Known limitations / open risks

1. **`main.qml` still doesn't create a desktop view.** Once Test #3's failure is actually
   resolved (or at least produces a real log), this is the next blocker — see "One thing
   worth asking for" above, which still stands.
2. **`Desktop.qml`'s shell-command execution is stubbed, not implemented** — it needs
   `org.kde.plasma5support`'s real QML type name confirmed first.
3. **The CMake build has still never actually run** in this environment.
   `plasma_install_package`'s argument order and `KDEInstallDirs6`/`KDECMakeSettings`
   haven't had a real CI pass yet.
4. **"plasmashell registers the same D-Bus name regardless of which shell it loads" is
   still an assumption**, not confirmed — worth checking in
   `systemctl --user status plasma-plasmashell.service` if the unit looks stuck rather
   than cleanly failed or running.
5. Nothing about running applications, the taskbar, or the launcher is implemented yet —
   intentionally, per the incremental-rollout instruction.

## Recommended next step

Before anything else: confirm the drop-in actually lands in skel (`PLASMA-TESTING.md`,
Step 2) — that alone rules hypothesis #1 in or out directly, independent of a full session
test. Then switch sessions and send back everything Step 4 asks for, success or failure.
Once `plasmashell` is confirmed alive and not crash-looping, the real
`main.qml`/`Desktop.qml` reference material (still requested, see above) is what unblocks
an actual visible desktop.
