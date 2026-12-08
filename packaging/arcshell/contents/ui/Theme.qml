// Theme.qml — ArcShell design tokens, ported from the Quickshell-based arcshell/Theme.qml.
// The token VALUES are unchanged (same colours, type, shape and motion as the Hyprland
// build). Only the file-reading mechanism changed: Quickshell's FileView/Quickshell.env()
// aren't available outside Quickshell, so this polls the same two files instead of
// watching them, using only standard Qt 6 QML APIs (QtQml's XMLHttpRequest and
// Qt.labs.platform's StandardPaths — both public, stable, documented).
//
// STATUS: implemented with standard APIs only; not run inside a real QML engine or
// Plasma session. You can sanity-check the file-reading logic on its own, independent of
// the rest of this package, with the `qml6` command-line runtime most Qt6 installs ship:
//   qml6 -e 'import QtQuick 2.0; Theme{}' Theme.qml   (or load it from a throwaway .qml)
pragma Singleton
import QtQuick
import Qt.labs.platform as Platform

QtObject {
    id: root

    property string mode: "dark"
    property bool reduceMotion: false
    readonly property bool dark: mode !== "light"

    // ---- colours (unchanged from the ArcOS specification / Hyprland build) ----
    readonly property color background: dark ? "#171A27" : "#F5F4F2"
    readonly property color surface: dark ? "#252A35" : "#FFFFFF"
    readonly property color elevated: dark ? "#303440" : "#ECEAE8"
    readonly property color text: dark ? "#F4F2F1" : "#25242A"
    readonly property color textDim: dark ? "#B5B3BE" : "#77747A"
    readonly property color accent: dark ? "#F28A7B" : "#D96F64"
    readonly property color onAccent: dark ? "#171A27" : "#FFFFFF"
    readonly property color border: dark ? Qt.rgba(1, 1, 1, 0.09) : Qt.rgba(0, 0, 0, 0.10)
    readonly property color hover: dark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.06)
    readonly property color danger: dark ? "#F2776B" : "#C8463A"
    readonly property real surfaceOpacity: 0.86

    // ---- type ----
    readonly property string font: "Inter"
    readonly property int fontSmall: 12
    readonly property int fontBase: 14
    readonly property int fontLarge: 18

    // ---- shape and spacing ----
    readonly property int radiusBar: 20
    readonly property int radiusPanel: 22
    readonly property int radiusControl: 12
    readonly property int space: 8
    readonly property int barHeight: 56
    readonly property int barMargin: 10
    readonly property int iconSize: 30

    // ---- motion ----
    readonly property int dur: reduceMotion ? 0 : 160

    readonly property string _home: {
        var u = Platform.StandardPaths.writableLocation(Platform.StandardPaths.HomeLocation)
        var s = u.toString()
        return s.indexOf("file://") === 0 ? s.substring(7) : s
    }

    function _read(path) {
        var xhr = new XMLHttpRequest()
        try {
            xhr.open("GET", "file://" + path, false)
            xhr.send()
        } catch (e) {
            return null
        }
        return (xhr.status === 200 || xhr.status === 0) ? xhr.responseText : null
    }

    function _reload() {
        var m = root._read(root._home + "/.config/arcos/mode")
        if (m !== null)
            root.mode = m.trim() === "light" ? "light" : "dark"
        var j = root._read(root._home + "/.config/arcos/ui.json")
        if (j !== null) {
            try {
                var d = JSON.parse(j)
                root.reduceMotion = !!(d.access && d.access.reduce_motion)
            } catch (e) {
                // keep the previous value rather than guess on a malformed file
            }
        }
    }

    property Timer _poll: Timer {
        interval: 2000
        running: true
        repeat: true
        triggeredOnStart: true
        onTriggered: root._reload()
    }
}
