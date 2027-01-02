pragma ComponentBehavior: Bound

import QtQuick
import org.kde.kirigami as Kirigami

// An icon and a 16-step bar. The frosted pill behind it comes from the ArcOS Plasma theme.
Item {
    id: root

    property int timeout: 1800
    property var osdValue
    property int osdMaxValue: 100
    property string osdAdditionalText: ""
    property string icon
    property bool showingProgress: false

    readonly property int steps: 16
    readonly property color ink: Kirigami.Theme.textColor
    readonly property int filled: showingProgress
        ? Math.ceil(Number(osdValue) / Math.max(1, osdMaxValue) * steps) : 0

    implicitWidth: 300
    implicitHeight: 40
    Accessible.role: Accessible.ProgressBar
    Accessible.name: showingProgress ? qsTr("%1 percent").arg(Number(osdValue)) : String(osdValue ?? "")

    Kirigami.Icon {
        id: symbol
        x: 8
        anchors.verticalCenter: parent.verticalCenter
        width: 26
        height: 26
        isMask: true
        color: root.ink
        // ArcOS glyphs for sound and screen; any other message keeps the icon Plasma asked for
        source: root.icon.startsWith("audio-volume") ? Qt.resolvedUrl(root.icon.includes("muted") ? "volume-mute.svg"
                    : root.icon.includes("low") ? "volume-low.svg" : "volume-high.svg")
              : root.icon.includes("brightness") ? Qt.resolvedUrl("sun.svg") : root.icon
    }

    Row {
        id: track
        visible: root.showingProgress
        anchors.left: symbol.right
        anchors.leftMargin: 14
        anchors.verticalCenter: parent.verticalCenter
        spacing: 2

        Repeater {
            model: root.steps

            delegate: Rectangle {
                required property int index
                width: 13
                height: 6
                radius: 1
                color: index < root.filled ? root.ink : Qt.alpha(root.ink, 0.25)
            }
        }
    }

    Text {
        visible: !root.showingProgress
        anchors.left: symbol.right
        anchors.leftMargin: 14
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        text: root.osdValue ?? ""
        textFormat: Text.PlainText
        elide: Text.ElideRight
        color: root.ink
        font.family: "Inter"
        font.pixelSize: 14
        font.weight: Font.DemiBold
    }
}
