pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts

// The dock's volume, Wi-Fi and battery icons. One button: it opens the Control Center.
Item {
    id: cluster

    property color ink
    property color hoverColor
    property int volume
    property bool muted
    property int wifi          // -1 no adapter, 0 not connected, 1-3 signal
    property int battery       // -1 no battery
    property bool charging
    signal clicked

    implicitWidth: row.implicitWidth + 20
    implicitHeight: 40
    Layout.minimumWidth: implicitWidth
    Layout.preferredWidth: implicitWidth
    Accessible.role: Accessible.Button
    Accessible.name: qsTr("Control Center")

    Rectangle {
        anchors.fill: parent
        radius: height / 2
        color: hover.hovered || tap.pressed ? cluster.hoverColor : "transparent"
    }

    Row {
        id: row
        anchors.centerIn: parent
        spacing: 9

        Glyph {
            name: cluster.muted || cluster.volume <= 0 ? "volume-mute" : cluster.volume < 55 ? "volume-low" : "volume-high"
            color: cluster.ink
            width: 19
            height: 19
        }

        Glyph {
            visible: cluster.wifi >= 0
            name: cluster.wifi === 0 ? "wifi-off" : "wifi" + Math.max(0, cluster.wifi)
            color: cluster.ink
            width: 19
            height: 19
        }

        Item {
            visible: cluster.battery >= 0
            width: 28
            height: 19

            Rectangle {
                id: cell
                anchors.verticalCenter: parent.verticalCenter
                width: 25
                height: 13
                radius: 4
                color: Qt.alpha(cluster.ink, 0.3)

                Rectangle {
                    width: Math.max(4, cell.width * cluster.battery / 100)
                    height: cell.height
                    radius: 4
                    color: cluster.charging ? "#0bae1f" : cluster.battery <= 20 ? "#e0483c" : cluster.ink
                }

                Text {
                    anchors.centerIn: parent
                    visible: cluster.charging
                    text: "\u26a1"
                    color: "#ffffff"
                    font.pixelSize: 10
                }
            }

            Rectangle {
                anchors.left: cell.right
                anchors.leftMargin: 1
                anchors.verticalCenter: parent.verticalCenter
                width: 2
                height: 5
                radius: 1
                color: cell.color
            }
        }
    }

    HoverHandler { id: hover }
    TapHandler { id: tap; onTapped: cluster.clicked() }
}
