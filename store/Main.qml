pragma ComponentBehavior: Bound
import QtQuick
import QtQuick.Controls.Basic
import QtQuick.Layouts

ApplicationWindow {
    id: w
    required property var api
    property var apps: []
    property var st: ({ installed: [], updates: [], queue: [], message: "" })
    property var pick: []
    property int at: 0
    property string view: "home"
    property string sure: ""
    property bool dark: Qt.styleHints.colorScheme === Qt.ColorScheme.Dark
    readonly property string term: search.text.trim().toLowerCase()
    readonly property color fg: dark ? "#f5f5f7" : "#1d1d1f"
    readonly property color sub: dark ? "#a1a1a6" : "#6e6e73"
    readonly property color fill: dark ? "#14ffffff" : "#0d000000"
    readonly property color line: dark ? "#1affffff" : "#14000000"
    readonly property color blue: "#0071e3"
    readonly property var titles: ({ home: "Home", games: "Games", all: "All apps", productivity: "Productivity", internet: "Internet & Communication",
        media: "Media & Audio", graphics: "Graphics & Design", utilities: "Utilities", library: "Library", updates: "Updates" })

    function get(id) { return apps.find(a => a.id === id) || { id: id, name: id, summary: "", icon: "" } }
    function inView(v, t) {
        if (t) return apps.filter(a => (a.name + a.summary).toLowerCase().includes(t))
        if (v === "all") return apps
        if (v === "library") return st.installed.map(get)
        if (v === "updates") return st.updates.map(get)
        return apps.filter(a => a.category === v)
    }
    function go(v) { search.clear(); sure = ""; view = v; flick.contentY = 0 }
    function label(id) {
        if (st.queue.includes(id)) return st.queue[0] === id ? "Working ✕" : "Waiting ✕"
        if (!st.installed.includes(id)) return "Get"
        if (view === "updates") return "Update"
        return view === "library" ? (sure === id ? "Confirm" : "Remove") : "Open"
    }
    function press(id) {
        const t = label(id)
        if (t.endsWith("✕")) api.cancel(id)
        else if (t === "Get") api.act("install", id)
        else if (t === "Update") api.act("update", id)
        else if (t === "Open") api.launch(id)
        else if (t === "Remove") sure = id
        else { sure = ""; api.act("uninstall", id) }
    }

    width: 1200
    height: 800
    minimumWidth: 760
    minimumHeight: 520
    visible: true
    title: "ArcOS Software Center"
    font.family: "Inter"
    color: dark ? "#171a2b" : "#cfd9ea"

    Connections {
        target: w.api
        function onState(json) {
            const d = JSON.parse(json)
            if (d.apps) {
                w.apps = d.apps
                w.pick = d.apps.filter(a => a.icon).slice(0, 30).sort(() => Math.random() - 0.5).slice(0, 5)
                w.at = 0
            }
            w.st = d
        }
    }
    Component.onCompleted: api.ready()
    Shortcut { sequence: "/"; onActivated: search.forceActiveFocus() }

    component Label1: Text { color: w.fg; textFormat: Text.PlainText; elide: Text.ElideRight; font.pixelSize: 14; font.family: w.font.family }
    component Pill: AbstractButton {
        id: p
        property color ink: w.blue
        property color paint: w.fill
        implicitWidth: Math.max(76, implicitContentWidth + 32)
        implicitHeight: 30
        scale: down ? 0.97 : 1
        Behavior on scale { NumberAnimation { duration: 160; easing.type: Easing.OutCubic } }
        contentItem: Label1 { text: p.text; color: p.ink; font.weight: Font.DemiBold; horizontalAlignment: Text.AlignHCenter; verticalAlignment: Text.AlignVCenter }
        background: Rectangle { radius: 15; color: p.paint; border.color: w.blue; border.width: p.visualFocus ? 2 : 0 }
        HoverHandler { cursorShape: Qt.PointingHandCursor }
    }
    component Icon: Rectangle {
        id: ic
        property string source
        radius: width * 0.23
        color: img.status === Image.Ready ? "transparent" : w.fill
        Image { id: img; anchors.fill: parent; source: ic.source; sourceSize: Qt.size(128, 128); asynchronous: true }
    }
    component AppRow: Item {
        id: r
        property var app
        implicitHeight: 65
        RowLayout {
            anchors.fill: parent
            spacing: 12
            Icon { source: r.app.icon || ""; Layout.preferredWidth: 44; Layout.preferredHeight: 44 }
            Column {
                Layout.fillWidth: true
                Layout.preferredWidth: 50
                Label1 { width: parent.width; text: r.app.name; font.weight: Font.Bold }
                Label1 { width: parent.width; text: r.app.summary; color: w.sub; font.pixelSize: 12 }
                TapHandler { onTapped: { sheet.app = r.app; sheet.open() } }
            }
            Pill { text: w.label(r.app.id); onClicked: w.press(r.app.id) }
        }
        Rectangle { anchors.bottom: parent.bottom; width: parent.width; height: 1; color: w.line }
    }

    // the soft wallpaper behind the glass
    Canvas {
        anchors.fill: parent
        property bool dark: w.dark
        onDarkChanged: requestPaint()
        onPaint: {
            const c = getContext("2d")
            c.reset()
            for (const [x, y, colour, clear, stop] of [[0.1, 0.9, "#f2a98a", "#00f2a98a", 0.55], [0.05, 0, "#8e7cf0", "#008e7cf0", 0.5]]) {
                const far = Math.hypot(Math.max(x, 1 - x) * width, Math.max(y, 1 - y) * height)
                const g = c.createRadialGradient(x * width, y * height, 0, x * width, y * height, far * stop)
                g.addColorStop(0, colour)
                g.addColorStop(1, clear)
                c.fillStyle = g
                c.fillRect(0, 0, width, height)
            }
        }
    }

    Rectangle {
        anchors.centerIn: parent
        width: Math.min(parent.width - 48, 1200)
        height: parent.height - 48
        radius: 20
        color: w.dark ? "#8c2c2c2e" : "#8cffffff"
        border.color: w.line

        ColumnLayout {
            x: 12
            y: 16
            width: 196
            height: parent.height - 32
            spacing: 2
            TextField {
                id: search
                Layout.fillWidth: true
                Layout.bottomMargin: 12
                placeholderText: "Search"
                placeholderTextColor: w.sub
                color: w.fg
                leftPadding: 12
                background: Rectangle { radius: 10; color: w.fill; border.color: w.blue; border.width: search.activeFocus ? 2 : 0 }
            }
            Repeater {
                model: Object.keys(w.titles)
                delegate: ColumnLayout {
                    id: entry
                    required property string modelData
                    readonly property bool current: w.view === modelData && !w.term
                    spacing: 2
                    Label1 {
                        visible: entry.modelData === "productivity" || entry.modelData === "library"
                        text: entry.modelData === "library" ? "Yours" : "Categories"
                        color: w.sub; font.pixelSize: 12; font.weight: Font.Bold
                        Layout.topMargin: 14; Layout.leftMargin: 10
                    }
                    AbstractButton {
                        id: nav
                        Layout.fillWidth: true
                        implicitHeight: 30
                        leftPadding: 10
                        contentItem: Label1 {
                            text: w.titles[entry.modelData] + (entry.modelData === "updates" && w.st.updates.length ? "  (" + w.st.updates.length + ")" : "")
                            color: entry.current ? "white" : w.fg
                            verticalAlignment: Text.AlignVCenter
                        }
                        background: Rectangle { radius: 8; color: entry.current ? w.blue : "transparent"; border.color: w.blue; border.width: nav.visualFocus ? 2 : 0 }
                        onClicked: w.go(entry.modelData)
                    }
                }
            }
            Item { Layout.fillHeight: true }
            Pill { text: "Refresh catalog"; ink: w.sub; paint: "transparent"; onClicked: w.api.reload() }
            Pill { text: "Switch light or dark"; ink: w.sub; paint: "transparent"; onClicked: w.dark = !w.dark }
        }

        Rectangle {
            x: 220
            y: 1
            width: parent.width - 221
            height: parent.height - 2
            topRightRadius: 19
            bottomRightRadius: 19
            color: w.dark ? "#d91c1c1e" : "#d9fbfbfd"

            Flickable {
                id: flick
                anchors.fill: parent
                anchors.topMargin: 12
                anchors.bottomMargin: 12
                contentHeight: page.height + 70
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                ScrollBar.vertical: ScrollBar {}

                Column {
                    id: page
                    x: 32
                    y: 16
                    width: flick.width - 64
                    spacing: 10
                    Label1 { text: w.term ? "Search" : w.titles[w.view]; font.pixelSize: 28; font.weight: Font.Bold; bottomPadding: 10 }
                    Item {
                        id: car
                        visible: w.view === "home" && !w.term && w.pick.length > 0
                        width: parent.width
                        height: 190
                        clip: true
                        HoverHandler { id: hover }
                        Row {
                            x: -w.at * car.width
                            Behavior on x { NumberAnimation { duration: 450; easing.type: Easing.InOutQuart } }
                            Repeater {
                                model: w.pick
                                delegate: Canvas {
                                    id: slide
                                    required property var modelData
                                    required property int index
                                    readonly property color base: ["#b56a00", "#0a64c2", "#6b3fa0", "#1c7c54", "#a83256"][index]
                                    width: car.width
                                    height: car.height
                                    onPaint: {
                                        const c = getContext("2d")
                                        c.reset()
                                        const g = c.createLinearGradient(0, 0, width, height)
                                        g.addColorStop(0, Qt.darker(base, 1.33))
                                        g.addColorStop(1, Qt.darker(base, 2.85))
                                        c.fillStyle = g
                                        c.roundedRect(0, 0, width, height, 18, 18)
                                        c.fill()
                                    }
                                    ColumnLayout {
                                        x: 64
                                        y: 20
                                        width: parent.width - 128
                                        height: parent.height - 52
                                        enabled: slide.index === w.at
                                        RowLayout {
                                            spacing: 12
                                            Icon { source: slide.modelData.icon; Layout.preferredWidth: 52; Layout.preferredHeight: 52 }
                                            Label1 { text: slide.modelData.name; color: "white"; font.pixelSize: 22; font.weight: Font.Bold }
                                        }
                                        Label1 { text: slide.modelData.summary; color: "white"; Layout.fillWidth: true }
                                        Pill { text: w.label(slide.modelData.id); ink: "black"; paint: "white"; onClicked: w.press(slide.modelData.id) }
                                    }
                                }
                            }
                        }
                        Repeater {
                            model: [-1, 1]
                            delegate: Pill {
                                required property int modelData
                                text: modelData < 0 ? "‹" : "›"
                                ink: "white"
                                paint: "#66000000"
                                implicitWidth: 36
                                implicitHeight: 36
                                x: modelData < 0 ? 14 : car.width - 50
                                y: 77
                                onClicked: w.at = (w.at + modelData + w.pick.length) % w.pick.length
                            }
                        }
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            y: car.height - 18
                            spacing: 6
                            Repeater {
                                model: w.pick.length
                                delegate: Rectangle { required property int index; width: 6; height: 6; radius: 3; color: index === w.at ? "white" : "#66ffffff" }
                            }
                        }
                        Timer {
                            interval: 5000
                            repeat: true
                            running: car.visible && !hover.hovered && !sheet.opened && w.pick.length > 1
                            onTriggered: w.at = (w.at + 1) % w.pick.length
                        }
                    }
                    Pill { text: "Update all"; visible: w.view === "updates" && !w.term && w.st.updates.length > 0; onClicked: w.st.updates.forEach(id => w.api.act("update", id)) }
                    Repeater {
                        model: w.view === "home" && !w.term ? ["games", "all"] : [w.view]
                        delegate: Column {
                            id: section
                            required property string modelData
                            readonly property bool home: w.view === "home" && !w.term
                            readonly property var items: home ? w.inView(modelData, "").slice(0, 6) : w.inView(modelData, w.term)
                            width: page.width
                            RowLayout {
                                visible: section.home
                                width: parent.width
                                height: 52
                                Label1 { text: section.modelData === "all" ? "Popular apps" : "Games"; font.pixelSize: 18; font.weight: Font.Bold; Layout.fillWidth: true }
                                Pill { text: "Show more"; paint: "transparent"; onClicked: w.go(section.modelData) }
                            }
                            Grid {
                                id: grid
                                columns: Math.max(1, Math.floor((section.width + 24) / 314))
                                columnSpacing: 24
                                Repeater {
                                    model: section.items
                                    delegate: AppRow { required property var modelData; app: modelData; width: (section.width - 24 * (grid.columns - 1)) / grid.columns }
                                }
                            }
                            Label1 { visible: !section.items.length; text: "Nothing here yet."; color: w.sub }
                        }
                    }
                }
            }
        }
    }

    Rectangle {
        visible: w.st.message !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        y: parent.height - height - 40
        width: Math.min(toast.implicitWidth + 40, parent.width - 40)
        height: 40
        radius: 20
        color: w.dark ? "#f22c2c2e" : "#f2ffffff"
        border.color: w.line
        Label1 { id: toast; anchors.centerIn: parent; width: parent.width - 40; text: w.st.message; horizontalAlignment: Text.AlignHCenter }
    }

    Popup {
        id: sheet
        property var app: ({ id: "", name: "", summary: "", icon: "", developer: "" })
        anchors.centerIn: Overlay.overlay
        width: 520
        padding: 28
        modal: true
        focus: true
        background: Rectangle { radius: 22; color: w.dark ? "#1c1c1e" : "#fbfbfd"; border.color: w.line }
        enter: Transition {
            NumberAnimation { property: "opacity"; from: 0; to: 1; duration: 200 }
            NumberAnimation { property: "scale"; from: 0.96; to: 1; duration: 200; easing.type: Easing.OutCubic }
        }
        contentItem: Column {
            spacing: 14
            Icon { source: sheet.app.icon || ""; width: 64; height: 64 }
            Label1 { width: parent.width; text: sheet.app.name; font.pixelSize: 18; font.weight: Font.Bold }
            Label1 { width: parent.width; text: sheet.app.developer || ""; color: w.sub }
            Label1 { width: parent.width; text: sheet.app.summary; wrapMode: Text.Wrap }
            Label1 { text: "Source: Flathub"; color: w.sub; font.pixelSize: 12 }
            Row {
                spacing: 8
                Pill { text: w.label(sheet.app.id); onClicked: { w.press(sheet.app.id); sheet.close() } }
                Pill { text: "Close"; onClicked: sheet.close() }
            }
        }
    }
}
