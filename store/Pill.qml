import QtQuick
import QtQuick.Controls.Basic

Button {
    id: pill
    padding: 6
    leftPadding: 16
    rightPadding: 16
    contentItem: Text {
        text: pill.text
        color: "#0a84ff"
        font.bold: true
        horizontalAlignment: Text.AlignHCenter
    }
    background: Rectangle { radius: height / 2; color: pill.down ? "#55808080" : "#28808080" }
}
