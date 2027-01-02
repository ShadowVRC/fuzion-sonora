import QtQuick
import QtQuick.Layouts

RowLayout {
    id: row
    required property var app
    required property var backend
    signal opened(var app)
    spacing: 12
    Image {
        source: row.app.icon || ""
        sourceSize: Qt.size(88, 88)
        Layout.preferredWidth: 44
        Layout.preferredHeight: 44
        asynchronous: true
    }
    Column {
        Layout.fillWidth: true
        Layout.preferredWidth: 100
        Text { width: parent.width; text: row.app.name; textFormat: Text.PlainText; color: palette.text; font.bold: true; elide: Text.ElideRight }
        Text { width: parent.width; text: row.app.win ? qsTr("Untested in Wine") : row.app.summary; textFormat: Text.PlainText; color: palette.text; opacity: 0.6; elide: Text.ElideRight }
        TapHandler { onTapped: row.opened(row.app) }
    }
    Pill {
        text: row.backend.busy.includes(row.app.id) ? qsTr("Working…") : row.backend.installed.includes(row.app.id) ? qsTr("Open") : qsTr("Get")
        enabled: !row.backend.busy.includes(row.app.id)
        onClicked: row.backend.act(row.app.id)
    }
}
