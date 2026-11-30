// Taskbar.qml - the floating ArcShell taskbar (one per screen).
// Centre: launcher button, search button, pinned and running apps. Right: clock.
// Not built yet (needs later phases): tray icons, Control Center, notification/calendar panel,
// hover tooltips. They are left out rather than shown as dead controls.
import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import Quickshell.Io

PanelWindow {
    id: bar

    required property var modelData
    screen: modelData

    anchors {
        bottom: true
        left: true
        right: true
    }
    margins {
        left: Theme.barMargin
        right: Theme.barMargin
        bottom: Theme.barMargin
    }
    implicitHeight: Theme.barHeight
    exclusiveZone: Theme.barHeight + Theme.barMargin
    color: "transparent"
    WlrLayershell.namespace: "arcshell-taskbar"

    // ---- the list of icons: pinned apps first, then other running apps ----
    function entryFor(id) {
        let e = DesktopEntries.byId(id);
        if (!e)
            e = DesktopEntries.heuristicLookup(id);
        return e;
    }
    function matches(top, entry) {
        if (!top || !entry || !top.appId)
            return false;
        const a = top.appId.toLowerCase();
        if (a === (entry.id || "").toLowerCase())
            return true;
        return !!entry.startupClass && a === entry.startupClass.toLowerCase();
    }
    // Windows parked on the hidden "special:minimized" workspace count as minimised
    function hyprFor(w) {
        const list = Hyprland.toplevels ? Hyprland.toplevels.values : [];
        return list.find(h => h.wayland === w) || null;
    }
    function isMinimized(w) {
        const h = hyprFor(w);
        if (!h)
            return false;
        const ws = h.workspace ? h.workspace.name : ((h.lastIpcObject || {}).workspace || {}).name;
        return ws === "special:minimized";
    }
    function buildItems() {
        const tops = ToplevelManager.toplevels.values;
        const apps = DesktopEntries.applications.values;   // referenced so the list refreshes when apps change
        const items = [];
        const used = [];
        for (const id of ShellConfig.pinned) {
            const entry = entryFor(id);
            if (!entry)
                continue;
            const mine = tops.filter(t => matches(t, entry));
            mine.forEach(t => used.push(t));
            items.push({ key: entry.id, pinId: id, entry: entry, windows: mine, pinned: true });
        }
        for (const t of tops) {
            if (used.indexOf(t) >= 0)
                continue;
            const entry = DesktopEntries.heuristicLookup(t.appId);
            const key = entry ? entry.id : t.appId;
            const existing = items.find(i => i.key === key);
            if (existing) {
                existing.windows.push(t);
            } else {
                items.push({ key: key, pinId: entry ? entry.id : "", entry: entry, windows: [t], pinned: false });
            }
        }
        return items;
    }
    property var items: buildItems()
    Timer {
        id: refresh
        interval: 150
        onTriggered: bar.items = bar.buildItems()
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            const n = event.name;
            if (n === "movewindow" || n === "movewindowv2" || n === "activespecial" || n === "activespecialv2"
                    || n === "openwindow" || n === "closewindow")
                refresh.restart();
        }
    }
    Connections {
        target: ToplevelManager.toplevels
        function onValuesChanged() { bar.items = bar.buildItems(); }
    }
    Connections {
        target: DesktopEntries.applications
        function onValuesChanged() { bar.items = bar.buildItems(); }
    }
    Connections {
        target: ShellConfig
        function onPinnedChanged() { bar.items = bar.buildItems(); }
    }

    function activeWindow(item) {
        return item.windows.find(w => w.activated) || null;
    }

    // ---- window actions (all go through arcos-win, which verifies the result with Hyprland) ----
    function norm(a) {
        return String(a || "").toLowerCase().replace(/^0x/, "");
    }
    function winAddress(w) {
        const h = hyprFor(w);
        return h ? String(h.address) : "";
    }
    property var maxed: ({})     // addresses arcos-win has maximised (read from its state file)
    function isMaxed(w) {
        return !!maxed[norm(winAddress(w))];
    }
    FileView {
        path: Theme.home + "/.cache/arcos/win-state.json"
        watchChanges: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            try {
                const d = JSON.parse(text());
                const m = {};
                for (const k of Object.keys(d.max || {}))
                    m[bar.norm(k)] = true;
                bar.maxed = m;
            } catch (e) {
                bar.maxed = {};
            }
        }
    }
    function doMinimize(w) {
        const a = winAddress(w);
        if (a)
            Quickshell.execDetached(["arcos-win", "minimize-window", a]);
    }
    function doRestore(w) {
        const a = winAddress(w);
        if (a)
            Quickshell.execDetached(["arcos-win", "restore-window", a]);
    }
    function doMaximize(w) {
        const a = winAddress(w);
        if (a)
            Quickshell.execDetached(["arcos-win", "maximize-window", a]);
    }
    function targetWindow(item) {
        return activeWindow(item) || item.windows.find(w => !isMinimized(w)) || item.windows[0];
    }
    function activate(item) {
        const hidden = item.windows.find(w => isMinimized(w));
        if (hidden && !item.windows.find(w => !isMinimized(w)))
            doRestore(hidden);
        else
            item.windows[0].activate();
    }
    function launch(item) {
        if (item.entry) {
            ShellConfig.pushRecent(item.entry.id);
            item.entry.execute();
        }
    }
    function clicked(item) {
        if (item.windows.length === 0) {
            launch(item);
            return;
        }
        const act = activeWindow(item);
        if (act) {
            doMinimize(act);
            return;
        }
        const hidden = item.windows.find(w => isMinimized(w));
        if (hidden) {
            doRestore(hidden);
            return;
        }
        item.windows[0].activate();
    }

    // ---- context menus ----
    readonly property real menuY: (bar.screen ? bar.screen.height : 1080) - Theme.barMargin - Theme.barHeight - 8

    function appMenu(item) {
        const e = item.entry;
        const wins = item.windows;
        const running = wins.length > 0;
        const m = [];
        m.push({ header: true, text: e ? e.name : item.key, icon: e ? Quickshell.iconPath(e.icon, true) : "" });
        m.push({ text: running ? "Activate" : "Open", run: () => running ? bar.activate(item) : bar.launch(item) });
        if (e && e.actions) {
            let n = 0;
            for (const a of e.actions) {
                if (n++ >= 5)
                    break;
                m.push({ text: a.name, run: () => a.execute() });
            }
        }
        if (running) {
            const t = targetWindow(item);
            const mini = isMinimized(t);
            m.push({ separator: true });
            if (mini) {
                m.push({ text: "Restore", run: () => bar.doRestore(t) });
            } else {
                m.push({ text: "Minimize", run: () => bar.doMinimize(t) });
                m.push({ text: isMaxed(t) ? "Restore down" : "Maximize", run: () => bar.doMaximize(t) });
            }
            m.push({ separator: true });
            m.push({ text: "Close Window", danger: true, run: () => t.close() });
            if (wins.length > 1)
                m.push({ text: "Close All Windows", danger: true, run: () => wins.forEach(w => w.close()) });
        }
        if (e && item.pinId) {
            m.push({ separator: true });
            m.push(item.pinned
                ? { text: "Unpin from Taskbar", run: () => ShellConfig.unpin(item.pinId) }
                : { text: "Pin to Taskbar", run: () => ShellConfig.pin(item.pinId) });
        }
        return m;
    }
    function barMenu() {
        return [
            { text: "Task Manager", run: () => Quickshell.execDetached(["resources"]) },
            { separator: true },
            { text: "Taskbar Settings", run: () => Quickshell.execDetached(["arcos-settings", "--page", "shell"]) },
            { text: "Open ArcOS Settings", run: () => Quickshell.execDetached(["arcos-settings"]) }
        ];
    }

    // ---- the bar ----
    Rectangle {
        id: body
        anchors.fill: parent
        radius: Theme.radiusBar
        color: Qt.rgba(Theme.surface.r, Theme.surface.g, Theme.surface.b, Theme.surfaceOpacity)
        border.width: 1
        border.color: Theme.border

        // right-click on an empty part of the bar
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.RightButton
            onClicked: mouse => Menus.show(bar.screen.name, Theme.barMargin + mouse.x, bar.menuY, "above", bar.barMenu())
        }

        // centred group
        Row {
            id: center
            anchors.centerIn: parent
            spacing: 4

            IconButton {
                id: launcherBtn
                onClicked: Quickshell.execDetached(["qs", "-c", "ArcShell", "ipc", "call", "search", "apps"])
                Image {
                    anchors.centerIn: parent
                    width: Theme.iconSize
                    height: Theme.iconSize
                    sourceSize: Qt.size(64, 64)
                    source: Quickshell.iconPath("arcos", true)
                }
            }
            IconButton {
                id: searchBtn
                onClicked: Quickshell.execDetached(["qs", "-c", "ArcShell", "ipc", "call", "search", "toggle"])
                // magnifier drawn from shapes so it follows the theme colour
                Item {
                    anchors.centerIn: parent
                    width: 20
                    height: 20
                    Rectangle {
                        x: 1
                        y: 1
                        width: 13
                        height: 13
                        radius: 7
                        color: "transparent"
                        border.width: 2
                        border.color: Theme.text
                    }
                    Rectangle {
                        x: 11
                        y: 15
                        width: 8
                        height: 2
                        radius: 1
                        color: Theme.text
                        rotation: 45
                        transformOrigin: Item.Left
                    }
                }
            }

            Rectangle {
                width: 1
                height: 26
                anchors.verticalCenter: parent.verticalCenter
                color: Theme.border
                visible: bar.items.length > 0
            }

            Repeater {
                model: bar.items
                delegate: IconButton {
                    id: appBtn
                    required property var modelData
                    readonly property bool running: modelData.windows.length > 0
                    readonly property bool active: !!bar.activeWindow(modelData)
                    readonly property bool allMinimized: running && modelData.windows.every(w => bar.isMinimized(w))
                    menuEnabled: true
                    onClicked: bar.clicked(modelData)
                    onRightClicked: (x, y) => Menus.show(bar.screen.name, Theme.barMargin + x, bar.menuY, "above", bar.appMenu(modelData))

                    Image {
                        anchors.centerIn: parent
                        width: Theme.iconSize
                        height: Theme.iconSize
                        sourceSize: Qt.size(64, 64)
                        source: appBtn.modelData.entry ? Quickshell.iconPath(appBtn.modelData.entry.icon, true) : ""
                    }
                    // running indicator
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: 2
                        height: 3
                        radius: 2
                        width: appBtn.active ? 16 : 6
                        visible: appBtn.running
                        opacity: appBtn.allMinimized ? 0.45 : 1
                        color: Theme.accent
                        Behavior on width { NumberAnimation { duration: Theme.dur; easing.type: Easing.OutCubic } }
                    }
                }
            }
        }

        // clock (display only until the notification/calendar panel exists)
        Column {
            anchors.right: parent.right
            anchors.rightMargin: 18
            anchors.verticalCenter: parent.verticalCenter
            spacing: 0
            Text {
                anchors.right: parent.right
                text: Qt.formatDateTime(clock.date, "h:mm AP")
                color: Theme.text
                font.family: Theme.font
                font.pixelSize: Theme.fontBase
                font.weight: Font.Medium
            }
            Text {
                anchors.right: parent.right
                text: Qt.formatDateTime(clock.date, "ddd, d MMM")
                color: Theme.textDim
                font.family: Theme.font
                font.pixelSize: Theme.fontSmall
            }
        }
    }

    SystemClock {
        id: clock
        precision: SystemClock.Minutes
    }
}
