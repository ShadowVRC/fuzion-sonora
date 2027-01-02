import QtQuick
import QtQuick.Layouts

// A quick setting: round icon (coral when on), name, current state, optional arrow.
Capsule {
    id: tile

    property string icon
    property string title
    property string subtitle
    property bool active
    property bool more
    property color ink
    property color dim

    Layout.fillWidth: true
    Layout.preferredWidth: 1
    Layout.preferredHeight: 58
    Accessible.name: title + " " + subtitle

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: 7
        anchors.rightMargin: 8
        spacing: 8

        Rectangle {
            Layout.preferredWidth: 44
            Layout.preferredHeight: 44
            radius: 22
            color: tile.active ? "#F28A7B" : Qt.alpha(tile.ink, 0.1)

            Glyph {
                anchors.centerIn: parent
                name: tile.icon
                color: tile.active ? "#1c1b1f" : tile.ink
            }
        }

        ColumnLayout {
            Layout.fillWidth: true
            spacing: 0

            Text {
                Layout.fillWidth: true
                text: tile.title
                elide: Text.ElideRight
                color: tile.ink
                font.family: "Inter"
                font.pixelSize: 12
                font.weight: Font.DemiBold
            }

            Text {
                Layout.fillWidth: true
                visible: text !== ""
                text: tile.subtitle
                elide: Text.ElideRight
                color: tile.dim
                font.family: "Inter"
                font.pixelSize: 11
            }
        }

        Glyph {
            visible: tile.more
            name: "chevron"
            color: tile.dim
            implicitWidth: 13
            implicitHeight: 13
        }
    }
}
