// ArcSearch.qml - Arc Search and the application launcher (one shared app list).
//   mode "search": compact floating search window (Super + Space, or the search button)
//   mode "apps":   the same window with the installed-application grid (launcher button)
// Implemented now: installed applications, recent apps, keyboard navigation, Escape and
// outside-click to close. Not built yet: files, clipboard, settings, commands, calculator,
// unit conversion, web search, contextual actions.
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland

PanelWindow {
    id: win

    property bool open: false
    property string mode: "search"
    property string query: ""
    property int current: 0

    visible: open
    onOpenChanged: if (open) Qt.callLater(() => field.forceActiveFocus())
    color: "transparent"
    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusiveZone: -1
    WlrLayershell.namespace: "arcshell-search"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    function toggle(m) {
        if (open && mode === m) {
            close();
            return;
        }
        const mon = Hyprland.focusedMonitor;
        const s = mon ? Quickshell.screens.find(x => x.name === mon.name) : null;
        screen = s ? s : Quickshell.screens[0];
        mode = m;
        query = "";
        current = 0;
        open = true;
        field.forceActiveFocus();
    }
    function close() {
        open = false;
        query = "";
    }

    // ---- results ----
    readonly property var allApps: DesktopEntries.applications.values.filter(e => !e.noDisplay)

    function score(e, q) {
        const n = (e.name || "").toLowerCase();
        if (n.startsWith(q))
            return 0;
        if (n.indexOf(q) >= 0)
            return 1;
        const extra = ((e.genericName || "") + " " + (e.comment || "")).toLowerCase();
        if (extra.indexOf(q) >= 0)
            return 2;
        return -1;
    }
    function results() {
        const q = query.trim().toLowerCase();
        const apps = allApps;
        if (q === "") {
            if (mode === "apps")
                return apps.slice().sort((a, b) => a.name.localeCompare(b.name));
            // search mode, nothing typed: recent apps, then pinned apps
            const ids = Array.from(ShellConfig.recent).concat(Array.from(ShellConfig.pinned));
            const out = [];
            for (const id of ids) {
                const e = apps.find(a => a.id === id);
                if (e && out.indexOf(e) < 0)
                    out.push(e);
            }
            return out.slice(0, 8);
        }
        const scored = [];
        for (const e of apps) {
            const s = score(e, q);
            if (s >= 0)
                scored.push({ e: e, s: s });
        }
        scored.sort((a, b) => a.s - b.s || a.e.name.localeCompare(b.e.name));
        const list = scored.map(x => x.e);
        return mode === "apps" ? list : list.slice(0, 8);
    }
    readonly property var shown: results()

    function launch(e) {
        if (!e)
            return;
        ShellConfig.pushRecent(e.id);
        e.execute();
        close();
    }
    function move(delta) {
        if (shown.length === 0)
            return;
        current = Math.max(0, Math.min(shown.length - 1, current + delta));
    }

    // click outside the panel closes it
    MouseArea {
        anchors.fill: parent
        onClicked: win.close()
    }

    Rectangle {
        id: panel
        anchors.horizontalCenter: parent.horizontalCenter
        y: win.mode === "apps" ? Math.max(40, (parent.height - height) / 2 - 40) : parent.height * 0.18
        width: win.mode === "apps" ? 760 : 640
        height: win.mode === "apps" ? 540 : searchColumn.implicitHeight + 24
        radius: Theme.radiusPanel
        color: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, 0.94)
        border.width: 1
        border.color: Theme.border
        opacity: win.open ? 1 : 0
        Behavior on opacity { NumberAnimation { duration: Theme.dur } }

        MouseArea {
            anchors.fill: parent   // swallow clicks inside the panel
        }

        Column {
            id: searchColumn
            anchors.fill: parent
            anchors.margins: 12
            spacing: 10

            // search field
            Rectangle {
                width: parent.width
                height: 46
                radius: Theme.radiusControl + 2
                color: Theme.elevated

                Item {
                    id: glyph
                    x: 14
                    anchors.verticalCenter: parent.verticalCenter
                    width: 18
                    height: 18
                    Rectangle {
                        x: 1
                        y: 1
                        width: 12
                        height: 12
                        radius: 6
                        color: "transparent"
                        border.width: 2
                        border.color: Theme.textDim
                    }
                    Rectangle {
                        x: 10
                        y: 14
                        width: 7
                        height: 2
                        radius: 1
                        color: Theme.textDim
                        rotation: 45
                        transformOrigin: Item.Left
                    }
                }
                TextInput {
                    id: field
                    anchors.left: glyph.right
                    anchors.leftMargin: 12
                    anchors.right: parent.right
                    anchors.rightMargin: 14
                    anchors.verticalCenter: parent.verticalCenter
                    color: Theme.text
                    selectionColor: Theme.accent
                    selectedTextColor: Theme.onAccent
                    font.family: Theme.font
                    font.pixelSize: Theme.fontLarge
                    clip: true
                    text: win.query
                    onTextChanged: {
                        win.query = text;
                        win.current = 0;
                    }
                    Keys.onEscapePressed: win.close()
                    Keys.onReturnPressed: win.launch(win.shown[win.current])
                    Keys.onEnterPressed: win.launch(win.shown[win.current])
                    Keys.onDownPressed: win.move(win.mode === "apps" ? 5 : 1)
                    Keys.onUpPressed: win.move(win.mode === "apps" ? -5 : -1)
                    Keys.onLeftPressed: event => { if (win.mode === "apps") win.move(-1); else event.accepted = false; }
                    Keys.onRightPressed: event => { if (win.mode === "apps") win.move(1); else event.accepted = false; }
                    Text {
                        visible: field.text.length === 0
                        text: win.mode === "apps" ? "Search applications" : "Search apps"
                        color: Theme.textDim
                        font: field.font
                    }
                }
            }

            // compact result list (search mode)
            ListView {
                id: list
                visible: win.mode === "search" && win.shown.length > 0
                width: parent.width
                height: visible ? Math.min(contentHeight, 8 * 52) : 0
                interactive: false
                model: ScriptModel { values: win.mode === "search" ? win.shown : [] }
                delegate: Rectangle {
                    id: row
                    required property var modelData
                    required property int index
                    width: ListView.view.width
                    height: 52
                    radius: Theme.radiusControl
                    color: index === win.current ? Theme.elevated : (rowMouse.containsMouse ? Theme.hover : "transparent")
                    Image {
                        id: rowIcon
                        x: 10
                        anchors.verticalCenter: parent.verticalCenter
                        width: 32
                        height: 32
                        sourceSize: Qt.size(64, 64)
                        source: Quickshell.iconPath(row.modelData.icon, true)
                    }
                    Column {
                        anchors.left: rowIcon.right
                        anchors.leftMargin: 12
                        anchors.right: parent.right
                        anchors.rightMargin: 12
                        anchors.verticalCenter: parent.verticalCenter
                        Text {
                            width: parent.width
                            elide: Text.ElideRight
                            text: row.modelData.name
                            color: Theme.text
                            font.family: Theme.font
                            font.pixelSize: Theme.fontBase
                        }
                        Text {
                            width: parent.width
                            elide: Text.ElideRight
                            text: row.modelData.comment || row.modelData.genericName || "Application"
                            color: Theme.textDim
                            font.family: Theme.font
                            font.pixelSize: Theme.fontSmall
                        }
                    }
                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: win.launch(row.modelData)
                    }
                }
            }

            Text {
                visible: win.shown.length === 0
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                topPadding: 12
                bottomPadding: 12
                text: win.query.trim() === "" ? "No applications found" : "No results for \u201c" + win.query.trim() + "\u201d"
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: Theme.fontBase
            }

            // application grid (launcher mode)
            GridView {
                id: grid
                visible: win.mode === "apps" && win.shown.length > 0
                width: parent.width
                height: visible ? panel.height - 24 - 46 - 10 : 0
                clip: true
                cellWidth: Math.floor(width / 5)
                cellHeight: 104
                currentIndex: win.current
                highlightFollowsCurrentItem: false
                onCurrentIndexChanged: positionViewAtIndex(currentIndex, GridView.Contain)
                model: ScriptModel { values: win.mode === "apps" ? win.shown : [] }
                delegate: Item {
                    id: cell
                    required property var modelData
                    required property int index
                    width: grid.cellWidth
                    height: grid.cellHeight
                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: 3
                        radius: Theme.radiusControl
                        color: cell.index === win.current ? Theme.elevated : (cellMouse.containsMouse ? Theme.hover : "transparent")
                    }
                    Image {
                        id: cellIcon
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: 12
                        width: 44
                        height: 44
                        sourceSize: Qt.size(96, 96)
                        source: Quickshell.iconPath(cell.modelData.icon, true)
                    }
                    Text {
                        anchors.top: cellIcon.bottom
                        anchors.topMargin: 8
                        anchors.left: parent.left
                        anchors.right: parent.right
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        horizontalAlignment: Text.AlignHCenter
                        elide: Text.ElideRight
                        text: cell.modelData.name
                        color: Theme.text
                        font.family: Theme.font
                        font.pixelSize: Theme.fontSmall
                    }
                    MouseArea {
                        id: cellMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: win.launch(cell.modelData)
                    }
                }
            }
        }
    }
}
