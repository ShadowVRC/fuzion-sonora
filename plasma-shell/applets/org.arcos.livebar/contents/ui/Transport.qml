import QtQuick

// Previous / play / pause / next, drawn so no icon theme can change their look.
Item {
    id: button

    property string kind          // "previous" | "play" | "pause" | "next"
    property string label
    property color ink
    signal clicked

    implicitWidth: 56
    implicitHeight: 44
    opacity: enabled ? 1 : 0.35
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: label
    Keys.onSpacePressed: clicked()
    Keys.onReturnPressed: clicked()

    Text {
        anchors.centerIn: parent
        text: button.kind === "previous" ? "\u23ea\ufe0e" : button.kind === "next" ? "\u23e9\ufe0e"
            : button.kind === "pause" ? "\u23f8\ufe0e" : "\u25b6\ufe0e"
        color: button.ink
        font.pixelSize: 28
        scale: tap.pressed ? 0.9 : 1
        Behavior on scale { NumberAnimation { duration: 110; easing.type: Easing.OutCubic } }
    }

    TapHandler { id: tap; onTapped: button.clicked() }
}
