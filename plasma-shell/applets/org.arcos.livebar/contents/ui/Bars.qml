pragma ComponentBehavior: Bound

import QtQuick

// "Something is playing" indicator. It does not measure the sound.
Row {
    id: bars

    property bool running
    property color ink: "#e8909c"
    spacing: 2
    height: 18

    Repeater {
        model: [0.35, 0.7, 1, 0.6, 0.85, 0.45]

        delegate: Rectangle {
            id: bar
            required property real modelData
            required property int index
            anchors.verticalCenter: parent.verticalCenter
            width: 3
            radius: 1.5
            height: Math.max(3, bars.height * modelData)
            color: bars.ink
            transform: Scale { id: stretch; origin.y: bar.height / 2; yScale: 1 }

            SequentialAnimation {
                running: bars.running
                loops: Animation.Infinite
                onStopped: stretch.yScale = 1
                NumberAnimation { target: stretch; property: "yScale"; to: 0.35; duration: 260 + bar.index * 45; easing.type: Easing.InOutSine }
                NumberAnimation { target: stretch; property: "yScale"; to: 1; duration: 320 - bar.index * 25; easing.type: Easing.InOutSine }
            }
        }
    }
}
