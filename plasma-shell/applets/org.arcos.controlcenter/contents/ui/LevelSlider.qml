import QtQuick
import QtQuick.Controls.Basic

// Thick track with a white fill, as in the Control Center design.
Slider {
    id: slider

    property color ink

    from: 0
    to: 100
    stepSize: 1
    implicitHeight: 30

    background: Rectangle {
        x: slider.leftPadding
        y: slider.topPadding + (slider.availableHeight - height) / 2
        width: slider.availableWidth
        height: 14
        radius: 7
        color: Qt.alpha(slider.ink, 0.22)

        Rectangle {
            width: Math.max(parent.height, slider.visualPosition * parent.width)
            height: parent.height
            radius: 7
            color: "#ffffff"
            border.width: 1
            border.color: Qt.rgba(0, 0, 0, 0.12)
        }
    }

    handle: Item {}
}
