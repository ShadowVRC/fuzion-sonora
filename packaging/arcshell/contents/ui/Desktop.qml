// Desktop.qml — the right-click desktop menu, ported from the Quickshell arcshell/Desktop.qml.
// The menu's ACTIONS are unchanged (same six items, same shell commands). Two things
// changed because the old code used Quickshell-only APIs that don't exist here:
//
//   1. The menu widget itself: Qt.labs.platform's Menu/MenuItem (public, stable Qt API)
//      instead of the project's own Quickshell Menus.qml helper.
//   2. Running the shell commands: this needs a real "run a command from QML" mechanism.
//      My best guess is Plasma 6's org.kde.plasma5support DataSource with the
//      "executable" engine (plasma5support is the compatibility library Plasma 6 ships
//      so the old Plasma5 DataEngine API keeps working) — but I'm not fully certain of
//      the exact import path/type name on your installed version, so it's left as a
//      clearly-marked TODO below rather than code that looks like it works but silently
//      no-ops if the import is wrong. Confirm with:
//        qmlplugindump org.kde.plasma5support 2.0
//      and wire runShell()/runCmd() to whatever that shows.
//
// Wallpaper rendering is deliberately NOT done here: that's left to Plasma's own
// org.kde.image wallpaper plugin (configured in the seeded containment config), reusing
// mature Plasma infrastructure instead of repainting the background ourselves.
//
// STATUS: menu structure and actions implemented and should be portable as written; how
// this file gets instantiated once per screen depends on the unverified Shell API noted
// in main.qml, and runShell()/runCmd() are stubs pending the plasma5support check above.
import QtQuick
import Qt.labs.platform as Platform

Item {
    id: desktopSurface

    readonly property string newFolderScript:
        'd="$(xdg-user-dir DESKTOP 2>/dev/null || echo "$HOME/Desktop")"; mkdir -p "$d"; n="New Folder"; i=1; ' +
        'while [ -e "$d/$n" ]; do i=$((i+1)); n="New Folder $i"; done; mkdir "$d/$n" && nautilus --select "$d/$n"'
    readonly property string wallpaperScript:
        'f=$(zenity --file-selection --title="Choose a wallpaper" --file-filter="Images | *.png *.jpg *.jpeg *.webp") ' +
        '&& [ -n "$f" ] && arcos-wallpaper "$f"'

    // TODO: wire to org.kde.plasma5support's DataSource("executable") — see header note.
    function runShell(script) { console.warn("ArcShell Desktop.qml: runShell() not wired yet:", script) }
    function runCmd(args) { console.warn("ArcShell Desktop.qml: runCmd() not wired yet:", args.join(" ")) }

    Platform.Menu {
        id: contextMenu
        Platform.MenuItem { text: "New Folder"; onTriggered: desktopSurface.runShell(desktopSurface.newFolderScript) }
        Platform.MenuItem { text: "Change Wallpaper\u2026"; onTriggered: desktopSurface.runShell(desktopSurface.wallpaperScript) }
        Platform.MenuSeparator {}
        Platform.MenuItem { text: "Personalize"; onTriggered: desktopSurface.runCmd(["arcos-settings", "--page", "appearance"]) }
        Platform.MenuItem { text: "Display Settings"; onTriggered: desktopSurface.runCmd(["arcos-settings", "--page", "display"]) }
        Platform.MenuItem { text: "Open ArcOS Settings"; onTriggered: desktopSurface.runCmd(["arcos-settings"]) }
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.RightButton
        onClicked: mouse => contextMenu.open()
    }
}
