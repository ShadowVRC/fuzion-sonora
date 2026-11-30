// Theme.qml - ArcOS design tokens for ArcShell (single place for colours, type, shape, motion).
// Dark / light follows ~/.config/arcos/mode (written by arcos-theme). Reduced motion follows
// access.reduce_motion in ~/.config/arcos/ui.json (written by arcos-ui / Settings).
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME")
    property string mode: "dark"
    property bool reduceMotion: false

    readonly property bool dark: mode !== "light"

    // ---- colours (from the ArcOS specification) ----
    readonly property color background: dark ? "#171A27" : "#F5F4F2"
    readonly property color surface: dark ? "#252A35" : "#FFFFFF"       // taskbar
    readonly property color elevated: dark ? "#303440" : "#ECEAE8"      // cards, fields, hover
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

    FileView {
        path: root.home + "/.config/arcos/mode"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: root.mode = text().trim() === "light" ? "light" : "dark"
    }

    FileView {
        path: root.home + "/.config/arcos/ui.json"
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            try {
                const d = JSON.parse(text());
                root.reduceMotion = !!(d.access && d.access.reduce_motion);
            } catch (e) {
                root.reduceMotion = false;
            }
        }
    }
}
