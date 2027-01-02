import QtQuick

Capsule {
    id: button

    property string icon
    property string label
    property color ink

    implicitWidth: 42
    implicitHeight: 42
    Accessible.name: label

    Glyph {
        anchors.centerIn: parent
        name: button.icon
        color: button.ink
    }
}
