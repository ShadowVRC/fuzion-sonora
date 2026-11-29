// IconButton.qml - a square taskbar button with hover and press feedback.
import QtQuick

Item {
    id: root
    signal clicked

    width: 46
    height: 46

    Rectangle {
        anchors.fill: parent
        anchors.margins: 1
        radius: Theme.radiusControl
        color: mouse.pressed ? Theme.elevated : (mouse.containsMouse ? Theme.hover : "transparent")
        Behavior on color { ColorAnimation { duration: Theme.dur } }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
