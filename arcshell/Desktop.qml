// Desktop.qml - the desktop surface (one per screen). It sits above the wallpaper and below windows
// and opens the desktop context menu on right-click.
// Desktop icons, View options and Sort icons are not built yet, so those menu entries are not shown.
import QtQuick
import Quickshell
import Quickshell.Wayland

PanelWindow {
    id: win

    required property var modelData
    screen: modelData

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusiveZone: -1
    color: "transparent"
    WlrLayershell.namespace: "arcshell-desktop"
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    readonly property string newFolderScript:
        'd="$(xdg-user-dir DESKTOP 2>/dev/null || echo "$HOME/Desktop")"; mkdir -p "$d"; n="New Folder"; i=1; '
        + 'while [ -e "$d/$n" ]; do i=$((i+1)); n="New Folder $i"; done; mkdir "$d/$n" && nautilus --select "$d/$n"'
    readonly property string wallpaperScript:
        'f=$(zenity --file-selection --title="Choose a wallpaper" --file-filter="Images | *.png *.jpg *.jpeg *.webp") '
        + '&& [ -n "$f" ] && arcos-wallpaper "$f"'

    function menuItems() {
        return [
            { text: "New Folder", run: () => Quickshell.execDetached(["sh", "-c", win.newFolderScript]) },
            { text: "Change Wallpaper\u2026", run: () => Quickshell.execDetached(["sh", "-c", win.wallpaperScript]) },
            { separator: true },
            { text: "Personalize", run: () => Quickshell.execDetached(["arcos-settings", "--page", "appearance"]) },
            { text: "Display Settings", run: () => Quickshell.execDetached(["arcos-settings", "--page", "display"]) },
            { text: "Open ArcOS Settings", run: () => Quickshell.execDetached(["arcos-settings"]) }
        ];
    }

    MouseArea {
        anchors.fill: parent
        acceptedButtons: Qt.RightButton
        onClicked: mouse => Menus.show(win.screen.name, mouse.x, mouse.y, "cursor", win.menuItems())
    }
}
