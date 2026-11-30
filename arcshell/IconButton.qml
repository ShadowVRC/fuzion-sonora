// IconButton.qml - a square taskbar button with hover and press feedback.
import QtQuick

Item {
    id: root
    signal clicked
    signal rightClicked(real x, real y)   // x, y: position inside the window, top centre of the button
    property bool menuEnabled: false      // when false, right-clicks pass through to whatever is underneath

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
        acceptedButtons: root.menuEnabled ? (Qt.LeftButton | Qt.RightButton) : Qt.LeftButton
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton) {
                const p = root.mapToItem(null, root.width / 2, 0);
                root.rightClicked(p.x, p.y);
            } else {
                root.clicked();
            }
        }
    }
}
