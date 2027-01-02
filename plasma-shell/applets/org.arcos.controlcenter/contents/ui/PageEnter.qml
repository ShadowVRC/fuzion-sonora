import QtQuick
import org.kde.kirigami as Kirigami

// A page slides a short way and fades as it becomes the current one.
ParallelAnimation {
    id: enter
    property Item page
    property real from: 26
    property real offset: 0

    NumberAnimation { target: enter.page; property: "opacity"; from: 0; to: 1; duration: Kirigami.Units.longDuration }
    NumberAnimation { target: enter; property: "offset"; from: enter.from; to: 0; duration: Kirigami.Units.longDuration * 1.3
                      easing.type: Easing.Bezier; easing.bezierCurve: [0.23, 1, 0.32, 1, 1, 1] }
}
