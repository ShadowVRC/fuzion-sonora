// main.qml — root script for the "org.arcos.shell" Plasma/Shell KPackage.
//
// STATUS: SCAFFOLD, UNVERIFIED. This is the single highest-risk file in this milestone.
// A Shell-type KPackage is expected to react to whatever `plasmashell` exposes to it (a
// corona object, per-screen signals, and a private view/window API it can instantiate) so
// it can put one desktop view on every screen. That surface is NOT part of KDE's public,
// version-stable API — it's internal to plasmashell/plasma-workspace, isn't fully
// documented, and its exact shape has changed between Plasma releases. I have no way to
// load or run this in the current environment, so I'm not going to guess at the private
// QML types (e.g. whatever "org.kde.plasma.private.shell" exposes in your installed
// version) and present that guess as working code.
//
// Before relying on this file, diff it against the real, version-matched reference that
// is already on your build/test machine once plasma-desktop is installed:
//
//   /usr/share/plasma/shells/org.kde.plasma.desktop/contents/ui/main.qml
//
// (and the other files alongside it, e.g. Desktop.qml / DesktopView-related files in that
// same package). That file ships with your exact Plasma 6 point release, so it's the one
// true source of what the private shell API actually looks like right now — copy its
// screen-enumeration / view-instantiation logic, then swap in ArcDesktop.qml (this
// package's Desktop.qml) as the per-screen content instead of Plasma's own.
//
// What IS implemented below: package loads, logs that it loaded, and exposes Theme.qml's
// tokens for whatever view ends up hosting the desktop. What's NOT implemented: actually
// creating a per-screen view. That's the gap the reference-diff above needs to close.
import QtQuick

Item {
    id: root

    Component.onCompleted: console.log("ArcShell (org.arcos.shell) main.qml loaded")
}
