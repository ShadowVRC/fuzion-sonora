pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

ApplicationWindow {
    id: window
    required property var backend
    property string view: "home"
    property int revision: 0
    property int slide: 0
    readonly property bool dark: Qt.styleHints.colorScheme === Qt.ColorScheme.Dark
    readonly property var titles: ({ home: "Home", games: "Games", linux: "Linux apps", windows: "Windows apps", productivity: "Productivity",
        internet: "Internet", media: "Media & Audio", graphics: "Graphics & Design", utilities: "Utilities", library: "Library" })

    function list(key: string, term: string, limit: int, rev: int): var { return backend.query(key, term, limit) }
    function details(app: var) { sheet.app = app; sheet.open() }

    width: 1100
    height: 720
    visible: true
    title: "ArcOS Software Center"
    color: dark ? "#d02c2c2e" : "#d0f2f2f7"
    palette.text: dark ? "#f5f5f7" : "#1d1d1f"
    palette.base: dark ? "#2c2c2e" : "#ffffff"

    Connections {
        target: window.backend
        function onCatalogChanged() { window.revision++; window.slide = 0 }
        function onChanged() { if (window.view === "library") window.revision++ }
    }
    Timer {
        interval: 5000
        repeat: true
        running: window.view === "home" && !hover.hovered && !sheet.opened && window.backend.featured.length > 1
        onTriggered: window.slide = (window.slide + 1) % window.backend.featured.length
    }

    RowLayout {
        anchors.fill: parent
        spacing: 0
        ColumnLayout {
            Layout.preferredWidth: 210
            Layout.fillWidth: false
            Layout.margins: 12
            spacing: 2
            TextField { id: search; placeholderText: "Search"; color: palette.text; Layout.fillWidth: true }
            Repeater {
                model: Object.keys(window.titles)
                delegate: AbstractButton {
                    id: nav
                    required property string modelData
                    readonly property bool current: window.view === modelData && !search.text
                    Layout.fillWidth: true
                    padding: 7
                    contentItem: Text { text: window.titles[nav.modelData]; color: nav.current ? "white" : palette.text }
                    background: Rectangle { radius: 8; color: nav.current ? "#0071e3" : "transparent" }
                    onClicked: { search.clear(); window.view = modelData }
                }
            }
            Item { Layout.fillHeight: true }
            Pill { text: "Refresh catalog"; onClicked: window.backend.reload() }
        }
        Rectangle {
            Layout.fillWidth: true
            Layout.fillHeight: true
            color: window.dark ? "#1c1c1e" : "#fbfbfd"
            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 24
                Text { text: search.text ? "Search" : window.titles[window.view]; color: palette.text; font.pixelSize: 28; font.bold: true }
                ScrollView {
                    id: scroll
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    contentWidth: availableWidth
                    clip: true
                    Column {
                        width: scroll.availableWidth
                        spacing: 12
                        Rectangle {
                            id: hero
                            readonly property var app: window.backend.featured[window.slide]
                            visible: window.view === "home" && !search.text && app !== undefined
                            width: parent.width
                            height: 170
                            radius: 18
                            color: "#1d3557"
                            HoverHandler { id: hover }
                            TapHandler { onTapped: window.details(hero.app) }
                            Row {
                                anchors.centerIn: parent
                                spacing: 20
                                Image { width: 80; height: 80; source: hero.app?.icon ?? "" }
                                Column {
                                    width: hero.width - 240
                                    Text { text: hero.app?.name ?? ""; textFormat: Text.PlainText; color: "white"; font.pixelSize: 24; font.bold: true }
                                    Text { width: parent.width; text: hero.app?.summary ?? ""; textFormat: Text.PlainText; color: "white"; wrapMode: Text.Wrap }
                                }
                            }
                            Pill { text: "‹"; x: 10; anchors.verticalCenter: parent.verticalCenter; onClicked: window.slide = (window.slide + window.backend.featured.length - 1) % window.backend.featured.length }
                            Pill { text: "›"; anchors.right: parent.right; anchors.rightMargin: 10; anchors.verticalCenter: parent.verticalCenter; onClicked: window.slide = (window.slide + 1) % window.backend.featured.length }
                        }
                        Repeater {
                            model: search.text || window.view !== "home" ? [window.view] : ["games", "linux", "windows"]
                            delegate: Column {
                                id: section
                                required property string modelData
                                readonly property bool home: window.view === "home" && !search.text
                                width: parent.width
                                spacing: 10
                                RowLayout {
                                    visible: section.home
                                    width: parent.width
                                    Text { text: window.titles[section.modelData]; color: palette.text; font.pixelSize: 18; font.bold: true; Layout.fillWidth: true }
                                    Pill { text: "Show more"; onClicked: window.view = section.modelData }
                                }
                                Repeater {
                                    model: window.list(section.modelData, search.text, section.home ? 6 : 100, window.revision)
                                    delegate: AppRow {
                                        required property var modelData
                                        app: modelData
                                        backend: window.backend
                                        width: section.width
                                        onOpened: a => window.details(a)
                                    }
                                }
                            }
                        }
                    }
                }
                Text { text: window.backend.message; textFormat: Text.PlainText; color: palette.text; elide: Text.ElideRight; Layout.fillWidth: true }
            }
        }
    }

    Dialog {
        id: sheet
        property var app: ({ id: "", name: "", summary: "", icon: "" })
        anchors.centerIn: parent
        width: 460
        modal: true
        padding: 24
        contentItem: Column {
            spacing: 12
            AppRow { app: sheet.app; backend: window.backend; width: parent.width }
            Text { width: parent.width; wrapMode: Text.Wrap; textFormat: Text.PlainText; color: palette.text
                text: [sheet.app.summary, sheet.app.developer, sheet.app.version, sheet.app.installSource, sheet.app.limitationNote].filter(t => t).join("\n") }
            Pill { text: "Remove"; visible: window.backend.installed.includes(sheet.app.id); onClicked: { window.backend.remove(sheet.app.id); sheet.close() } }
        }
    }
}
