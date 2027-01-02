/*
 * ArcOS Sonora Spotlight Launcher (org.arcos.launcher)
 * - Single Arc logo button on the dock (Search icon removed)
 * - Opens with the Super (Meta) key
 * - Loads every installed system app via /usr/local/bin/arcos-apps (fast JSON)
 * - Instant search across apps + KRunner results (no scope errors)
 */
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.plasma5support as Plasma5Support
import org.kde.plasma.private.kicker as Kicker
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    readonly property color accent: "#F28A7B"
    readonly property bool isDark: Kirigami.Theme.backgroundColor.r < 0.5
    readonly property color glassBg: isDark ? Qt.rgba(0.10, 0.12, 0.17, 0.90) : Qt.rgba(0.96, 0.96, 0.95, 0.92)
    readonly property color cardBg: isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.05)
    readonly property color cardHover: isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.10)
    readonly property color borderCol: isDark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.10)
    readonly property color fgPrimary: isDark ? "#F4F2F1" : "#25242A"
    readonly property color fgMuted: isDark ? "#B5B3BE" : "#6F6D75"

    property string searchQuery: ""
    property string selectedCategory: "All"
    property var allApps: []
    property var displayApps: []

    readonly property var categories: [
        { id: "All", label: "All" },
        { id: "Productivity", label: "Productivity" },
        { id: "Browsers", label: "Browsers" },
        { id: "Communication", label: "Communication" },
        { id: "Media", label: "Media" },
        { id: "Games", label: "Games" },
        { id: "Dev", label: "Dev" }
    ]

    switchWidth: 680
    switchHeight: 500
    preferredRepresentation: compactRepresentation

    Plasma5Support.DataSource {
        id: exec
        engine: "executable"
        connectedSources: []
        onNewData: (sourceName, data) => {
            if (sourceName === "/usr/local/bin/arcos-apps") {
                const raw = (data["stdout"] || "").trim();
                if (raw.length > 0) {
                    try {
                        root.allApps = JSON.parse(raw);
                        root.refreshFilter();
                    } catch (e) {
                        console.warn("arcos-apps JSON parse failed:", e);
                    }
                }
            }
            disconnectSource(sourceName);
        }
    }

    Kicker.RunnerModel {
        id: runnerModel
        query: root.searchQuery
        appletInterface: root
        mergeResults: true
    }

    function loadApps() {
        exec.connectSource("/usr/local/bin/arcos-apps");
    }

    function refreshFilter() {
        const q = root.searchQuery.trim().toLowerCase();
        if (q.length > 0) {
            root.displayApps = root.allApps.filter(a =>
                a.name.toLowerCase().indexOf(q) !== -1 ||
                (a.comment && a.comment.toLowerCase().indexOf(q) !== -1) ||
                (a.category && a.category.toLowerCase().indexOf(q) !== -1)
            );
        } else if (root.selectedCategory === "All") {
            root.displayApps = root.allApps;
        } else {
            root.displayApps = root.allApps.filter(a => a.category === root.selectedCategory);
        }
    }

    function launchApp(app) {
        if (!app || !app.exec) return;
        const safeExec = app.terminal ? ("konsole -e " + app.exec) : app.exec;
        exec.connectSource("sh -c 'setsid -f " + safeExec.replace(/'/g, "'\\''") + " >/dev/null 2>&1'");
        root.expanded = false;
    }

    function triggerRunner(modelObj, row) {
        if (modelObj) {
            modelObj.trigger(row, "", null);
        }
        root.expanded = false;
    }

    Component.onCompleted: loadApps()

    onExpandedChanged: {
        if (expanded) {
            root.searchQuery = "";
            root.selectedCategory = "All";
            refreshFilter();
            loadApps(); // picks up apps installed since the last time
        }
    }

    // Single Arc logo button on the dock (no duplicate Search icon)
    compactRepresentation: Item {
        id: compactRoot
        implicitWidth: 42
        implicitHeight: 42
        Layout.preferredWidth: 42
        Layout.minimumWidth: 42
        Layout.maximumWidth: 42
        Layout.preferredHeight: 42
        Layout.alignment: Qt.AlignVCenter

        Rectangle {
            anchors.centerIn: parent
            width: 38
            height: 38
            radius: 12
            color: arcHover.hovered ? root.cardHover : "transparent"
            Behavior on color { ColorAnimation { duration: 100 } }
        }

        Kirigami.Icon {
            anchors.centerIn: parent
            width: 24
            height: 24
            isMask: true
            color: Kirigami.Theme.textColor
            source: Qt.resolvedUrl("../launcher.svg")
        }

        HoverHandler { id: arcHover }
        TapHandler {
            onTapped: root.expanded = !root.expanded
        }
    }

    // Floating Spotlight overlay
    fullRepresentation: Item {
        id: panel
        // rise and fade in each time it opens
        transform: Translate { id: menuCardRise }
        ParallelAnimation {
            id: menuCardEnter
            NumberAnimation { target: panel; property: "opacity"; from: 0; to: 1; duration: Kirigami.Units.longDuration }
            NumberAnimation { target: menuCardRise; property: "y"; from: 18; to: 0; duration: Kirigami.Units.longDuration * 1.4
                              easing.type: Easing.Bezier; easing.bezierCurve: [0.23, 1, 0.32, 1, 1, 1] }
        }
        Connections {
            target: root
            function onExpandedChanged() { if (root.expanded) menuCardEnter.restart(); }
        }
        Component.onCompleted: menuCardEnter.start()

        Layout.preferredWidth: 680
        Layout.preferredHeight: 500
        Layout.minimumWidth: 540
        Layout.minimumHeight: 400

        Connections {
            target: root
            function onExpandedChanged() {
                if (root.expanded) {
                    searchInput.text = "";
                    searchInput.forceActiveFocus();
                }
            }
        }

        Rectangle {
            anchors.fill: parent
            radius: 22
            color: root.glassBg
            border.color: root.borderCol
            border.width: 1
            clip: true

            ColumnLayout {
                anchors.fill: parent
                anchors.margins: 18
                spacing: 14

                // Search bar
                Rectangle {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 46
                    radius: 14
                    color: root.cardBg
                    border.color: searchInput.activeFocus ? root.accent : root.borderCol
                    border.width: 1

                    RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 14
                        anchors.rightMargin: 14
                        spacing: 10

                        // Inline magnifying glass glyph (never replaced by a squircle)
                        Text {
                            text: "⌕"
                            color: root.fgMuted
                            font.pixelSize: 20
                            font.weight: Font.Medium
                        }

                        QQC2.TextField {
                            id: searchInput
                            Layout.fillWidth: true
                            background: null
                            color: root.fgPrimary
                            placeholderText: "Search apps or files..."
                            placeholderTextColor: root.fgMuted
                            font.family: "Inter"
                            font.pixelSize: 16
                            font.weight: Font.Medium
                            selectByMouse: true
                            focus: true

                            onTextChanged: {
                                root.searchQuery = text;
                                root.refreshFilter();
                            }

                            Keys.onEscapePressed: root.expanded = false
                            Keys.onReturnPressed: {
                                if (root.displayApps.length > 0) {
                                    root.launchApp(root.displayApps[0]);
                                } else if (root.searchQuery.trim().length > 0 && runnerModel.count > 0) {
                                    const firstGroup = runnerModel.modelForRow(0);
                                    if (firstGroup && firstGroup.count > 0) {
                                        root.triggerRunner(firstGroup, 0);
                                    }
                                }
                            }
                        }

                        Text {
                            visible: searchInput.text.length > 0
                            text: "Esc"
                            color: root.fgMuted
                            font.family: "Inter"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                        }
                    }
                }

                // Category filter pills (shown when browsing)
                Flickable {
                    visible: root.searchQuery.trim().length === 0
                    Layout.fillWidth: true
                    Layout.preferredHeight: 34
                    contentWidth: catRow.width
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Row {
                        id: catRow
                        spacing: 8

                        Repeater {
                            model: root.categories
                            delegate: Rectangle {
                                required property var modelData
                                readonly property bool active: root.selectedCategory === modelData.id
                                height: 30
                                width: pillLabel.implicitWidth + 24
                                radius: 15
                                color: active ? root.accent : root.cardBg
                                border.color: active ? "transparent" : root.borderCol
                                border.width: 1
                                Behavior on color { ColorAnimation { duration: 100 } }

                                Text {
                                    id: pillLabel
                                    anchors.centerIn: parent
                                    text: parent.modelData.label
                                    color: parent.active ? "#171A27" : root.fgPrimary
                                    font.family: "Inter"
                                    font.pixelSize: 12
                                    font.weight: parent.active ? Font.DemiBold : Font.Medium
                                }

                                TapHandler {
                                    onTapped: {
                                        root.selectedCategory = parent.modelData.id;
                                        root.refreshFilter();
                                    }
                                }
                            }
                        }
                    }
                }

                // 5-column App Grid (browse mode)
                GridView {
                    id: appGrid
                    visible: root.searchQuery.trim().length === 0
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    cellWidth: Math.floor(width / 5)
                    cellHeight: 96
                    model: root.displayApps

                    delegate: Item {
                        required property var modelData
                        width: appGrid.cellWidth
                        height: appGrid.cellHeight

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 4
                            radius: 14
                            color: itemHover.hovered ? root.cardHover : "transparent"
                            Behavior on color { ColorAnimation { duration: 90 } }

                            ColumnLayout {
                                anchors.centerIn: parent
                                spacing: 6
                                width: parent.width - 10

                                Kirigami.Icon {
                                    Layout.alignment: Qt.AlignHCenter
                                    width: 46
                                    height: 46
                                    source: modelData.icon || "application-x-executable"
                                }

                                Text {
                                    Layout.fillWidth: true
                                    horizontalAlignment: Text.AlignHCenter
                                    elide: Text.ElideRight
                                    text: modelData.name
                                    color: root.fgPrimary
                                    font.family: "Inter"
                                    font.pixelSize: 11
                                    font.weight: Font.Medium
                                }
                            }
                        }

                        HoverHandler { id: itemHover }
                        TapHandler {
                            onTapped: root.launchApp(modelData)
                        }
                    }
                }

                // Search Mode: Instant App Matches + KRunner File/Calc Matches
                Flickable {
                    visible: root.searchQuery.trim().length > 0
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    contentWidth: width
                    contentHeight: searchCol.implicitHeight
                    boundsBehavior: Flickable.StopAtBounds

                    ColumnLayout {
                        id: searchCol
                        width: parent.width
                        spacing: 10

                        // Instant app matches
                        Text {
                            visible: root.displayApps.length > 0
                            text: "Applications"
                            color: root.fgMuted
                            font.family: "Inter"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            Layout.leftMargin: 6
                        }

                        Repeater {
                            model: root.displayApps
                            delegate: Rectangle {
                                id: appRow
                                required property var modelData
                                Layout.fillWidth: true
                                Layout.preferredHeight: 48
                                radius: 12
                                color: aHover.hovered ? root.cardHover : root.cardBg

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    spacing: 12

                                    Kirigami.Icon {
                                        width: 28
                                        height: 28
                                        source: appRow.modelData.icon || "application-x-executable"
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1
                                        Text {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: appRow.modelData.name
                                            color: root.fgPrimary
                                            font.family: "Inter"
                                            font.pixelSize: 13
                                            font.weight: Font.DemiBold
                                        }
                                        Text {
                                            visible: !!appRow.modelData.comment
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: appRow.modelData.comment || ""
                                            color: root.fgMuted
                                            font.family: "Inter"
                                            font.pixelSize: 11
                                        }
                                    }

                                    Text {
                                        visible: aHover.hovered
                                        text: "↵ open"
                                        color: root.accent
                                        font.family: "Inter"
                                        font.pixelSize: 11
                                        font.weight: Font.DemiBold
                                    }
                                }

                                HoverHandler { id: aHover }
                                TapHandler { onTapped: root.launchApp(appRow.modelData) }
                            }
                        }

                        // KRunner results (files, calculator, etc.)
                        Repeater {
                            model: runnerModel
                            delegate: ColumnLayout {
                                id: groupCol
                                required property int index
                                required property string display
                                Layout.fillWidth: true
                                spacing: 4
                                readonly property var subModel: runnerModel.modelForRow(index)

                                Text {
                                    visible: groupCol.subModel && groupCol.subModel.count > 0 && groupCol.display !== "Applications"
                                    text: groupCol.display
                                    color: root.fgMuted
                                    font.family: "Inter"
                                    font.pixelSize: 11
                                    font.weight: Font.DemiBold
                                    Layout.leftMargin: 6
                                }

                                Repeater {
                                    model: (groupCol.display !== "Applications") ? groupCol.subModel : null
                                    delegate: Rectangle {
                                        id: rRow
                                        required property int index
                                        required property string display
                                        required property string description
                                        required property var decoration
                                        Layout.fillWidth: true
                                        Layout.preferredHeight: 46
                                        radius: 12
                                        color: rHover.hovered ? root.cardHover : root.cardBg

                                        RowLayout {
                                            anchors.fill: parent
                                            anchors.leftMargin: 12
                                            anchors.rightMargin: 12
                                            spacing: 12

                                            Kirigami.Icon {
                                                width: 24
                                                height: 24
                                                source: rRow.decoration
                                            }
                                            ColumnLayout {
                                                Layout.fillWidth: true
                                                spacing: 1
                                                Text {
                                                    Layout.fillWidth: true
                                                    elide: Text.ElideRight
                                                    text: rRow.display
                                                    color: root.fgPrimary
                                                    font.family: "Inter"
                                                    font.pixelSize: 13
                                                    font.weight: Font.DemiBold
                                                }
                                                Text {
                                                    visible: rRow.description.length > 0
                                                    Layout.fillWidth: true
                                                    elide: Text.ElideRight
                                                    text: rRow.description
                                                    color: root.fgMuted
                                                    font.family: "Inter"
                                                    font.pixelSize: 11
                                                }
                                            }
                                        }

                                        HoverHandler { id: rHover }
                                        TapHandler { onTapped: root.triggerRunner(groupCol.subModel, rRow.index) }
                                    }
                                }
                            }
                        }

                        Text {
                            visible: root.displayApps.length === 0 && runnerModel.count === 0
                            Layout.alignment: Qt.AlignHCenter
                            Layout.topMargin: 28
                            text: "No results found"
                            color: root.fgMuted
                            font.family: "Inter"
                            font.pixelSize: 13
                        }
                    }
                }
            }
        }
    }
}
