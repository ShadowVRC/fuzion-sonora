import QtQuick

// The glass pill every Control Center item is made of.
Rectangle {
    id: capsule

    property bool isDark
    property bool interactive: true
    signal clicked

    radius: height / 2
    color: Qt.rgba(isDark ? 1 : 0, isDark ? 1 : 0, isDark ? 1 : 0,
                   tap.pressed && interactive ? 0.18 : hover.hovered && interactive ? 0.13 : 0.08)
    border.width: 1
    border.color: Qt.rgba(1, 1, 1, isDark ? 0.14 : 0.55)
    scale: tap.pressed && interactive ? 0.97 : 1
    activeFocusOnTab: interactive
    Accessible.role: Accessible.Button

    Behavior on scale { NumberAnimation { duration: 120; easing.type: Easing.OutCubic } }

    Keys.onSpacePressed: clicked()
    Keys.onReturnPressed: clicked()
    HoverHandler { id: hover }
    TapHandler { id: tap; enabled: capsule.interactive; onTapped: capsule.clicked() }

    Rectangle {
        anchors.fill: parent
        radius: parent.radius
        color: "transparent"
        border.width: 2
        border.color: "#F28A7B"
        visible: capsule.activeFocus
    }
}
