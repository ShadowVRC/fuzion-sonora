/*
 * ArcOS Sonora Spotlight Launcher (org.arcos.launcher)
 * Built on KDE Plasma 6 Kicker models (RootModel + RunnerModel).
 * Opens with the Super (Meta) key or from the dock Arc / Search buttons.
 * No AI chat ("Ask Dex") — pure search, apps, and files.
 */
pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import QtQuick.Controls as QQC2
import org.kde.plasma.plasmoid
import org.kde.plasma.core as PlasmaCore
import org.kde.plasma.components as PC3
import org.kde.plasma.private.kicker as Kicker
import org.kde.kirigami as Kirigami

PlasmoidItem {
    id: root

    readonly property color accent: "#F28A7B"
    readonly property color accentDark: "#D96F64"
    readonly property bool isDark: Kirigami.Theme.backgroundColor.r < 0.5
    readonly property color glassBg: isDark ? Qt.rgba(0.11, 0.13, 0.18, 0.88) : Qt.rgba(0.96, 0.96, 0.95, 0.90)
    readonly property color cardBg: isDark ? Qt.rgba(1, 1, 1, 0.08) : Qt.rgba(0, 0, 0, 0.05)
    readonly property color cardHover: isDark ? Qt.rgba(1, 1, 1, 0.14) : Qt.rgba(0, 0, 0, 0.09)
    readonly property color borderCol: isDark ? Qt.rgba(1, 1, 1, 0.16) : Qt.rgba(0, 0, 0, 0.10)
    readonly property color fgPrimary: isDark ? "#F4F2F1" : "#25242A"
    readonly property color fgMuted: isDark ? "#B5B3BE" : "#6F6D75"

    property string selectedCategory: "All"
    property var allApps: []
    property var filteredApps: []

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

    Kicker.RootModel {
        id: rootModel
        autoPopulate: true
        appletInterface: root
        flat: true
        sorted: true
        showAllApps: true
        showAllAppsCategorized: false
        showRecentApps: false
        showRecentDocs: false
        showPowerSession: false
        showTopLevelItems: true

        onRefreshed: root.rebuildAppList()
    }

    Kicker.RunnerModel {
        id: runnerModel
        query: searchInput ? searchInput.text : ""
        appletInterface: root
        mergeResults: true
    }

    function classifyApp(name, desc) {
        const s = (name + " " + desc).toLowerCase();
        if (/(chrom|firefox|brave|browser|web|surf)/.test(s)) return "Browsers";
        if (/(discord|mail|chat|messag|slack|teams|telegram|neochat)/.test(s)) return "Communication";
        if (/(vlc|music|video|audio|photo|image|gwenview|elisa|obs|media|sound|kamoso|camera)/.test(s)) return "Media";
        if (/(steam|game|lutris|heroic|wine|proton|minecraft|roblox)/.test(s)) return "Games";
        if (/(code|terminal|konsole|git|editor|kate|python|dev|sdk|studio|vim|neovim)/.test(s)) return "Dev";
        return "Productivity";
    }

    function rebuildAppList() {
        const out = [];
        // In Plasma 6 Kicker RootModel with flat: true, apps are in the model items
        const count = rootModel.count;
        for (let i = 0; i < count; i++) {
            const idx = rootModel.index(i, 0);
            const label = String(rootModel.data(idx, Qt.DisplayRole) || "");
            const desc = String(rootModel.data(idx, Qt.ToolTipRole) || "");
            const deco = rootModel.data(idx, Qt.DecorationRole);
            const isSep = label === "" || label === "---";
            if (!isSep && label !== "All Applications" && label !== "Recent" && label !== "Power / Session") {
                out.push({
                    row: i,
                    name: label,
                    description: desc,
                    icon: deco,
                    category: classifyApp(label, desc)
                });
            }
        }
        allApps = out;
        applyCategoryFilter();
    }

    function applyCategoryFilter() {
        if (selectedCategory === "All") {
            filteredApps = allApps;
        } else {
            filteredApps = allApps.filter(a => a.category === selectedCategory);
        }
    }

    function triggerApp(row) {
        rootModel.trigger(row, "", null);
        root.expanded = false;
    }

    function triggerRunner(modelObj, row) {
        if (modelObj) {
            modelObj.trigger(row, "", null);
        }
        root.expanded = false;
    }

    onExpandedChanged: {
        if (expanded) {
            searchInput.text = "";
            selectedCategory = "All";
            rebuildAppList();
            searchInput.forceActiveFocus();
        }
    }

    // Compact dock representation: Arc logo + Search magnifying glass side-by-side
    compactRepresentation: RowLayout {
        spacing: 6
        Layout.preferredHeight: 40

        Item {
            width: 38
            height: 38
            Layout.alignment: Qt.AlignVCenter

            Rectangle {
                anchors.fill: parent
                radius: 11
                color: arcHover.hovered ? root.cardHover : "transparent"
                Behavior on color { ColorAnimation { duration: 120 } }
            }

            Kirigami.Icon {
                anchors.centerIn: parent
                width: 24
                height: 24
                source: "file:///usr/share/arcos/logo/arcos-logo.svg"
            }

            HoverHandler { id: arcHover }
            TapHandler {
                onTapped: {
                    root.selectedCategory = "All";
                    root.expanded = !root.expanded;
                }
            }
        }

        Item {
            width: 34
            height: 38
            Layout.alignment: Qt.AlignVCenter

            Rectangle {
                anchors.fill: parent
                radius: 11
                color: searchHover.hovered ? root.cardHover : "transparent"
                Behavior on color { ColorAnimation { duration: 120 } }
            }

            Kirigami.Icon {
                anchors.centerIn: parent
                width: 18
                height: 18
                source: "search"
                color: root.fgPrimary
            }

            HoverHandler { id: searchHover }
            TapHandler {
                onTapped: {
                    root.expanded = !root.expanded;
                }
            }
        }
    }

    // Floating Spotlight overlay
    fullRepresentation: Item {
        id: panel
        Layout.preferredWidth: 680
        Layout.preferredHeight: 500
        Layout.minimumWidth: 560
        Layout.minimumHeight: 420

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

                // Search bar (matching the Spotlight reference video)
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

                        Kirigami.Icon {
                            width: 18
                            height: 18
                            source: "search"
                            color: root.fgMuted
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

                            Keys.onEscapePressed: root.expanded = false
                            Keys.onReturnPressed: {
                                if (text.trim().length > 0 && runnerModel.count > 0) {
                                    const firstGroup = runnerModel.modelForRow(0);
                                    if (firstGroup && firstGroup.count > 0) {
                                        root.triggerRunner(firstGroup, 0);
                                    }
                                } else if (root.filteredApps.length > 0) {
                                    root.triggerApp(root.filteredApps[0].row);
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

                // Category filter pills (shown when not typing a search query)
                Flickable {
                    visible: searchInput.text.trim().length === 0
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
                                Behavior on color { ColorAnimation { duration: 120 } }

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
                                        root.applyCategoryFilter();
                                    }
                                }
                            }
                        }
                    }
                }

                // 5-column App Grid (browse mode)
                GridView {
                    id: appGrid
                    visible: searchInput.text.trim().length === 0
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    cellWidth: Math.floor(width / 5)
                    cellHeight: 98
                    model: root.filteredApps

                    delegate: Item {
                        required property var modelData
                        width: appGrid.cellWidth
                        height: appGrid.cellHeight

                        Rectangle {
                            anchors.fill: parent
                            anchors.margins: 4
                            radius: 14
                            color: itemHover.hovered ? root.cardHover : "transparent"
                            Behavior on color { ColorAnimation { duration: 100 } }

                            ColumnLayout {
                                anchors.centerIn: parent
                                spacing: 7
                                width: parent.width - 12

                                Kirigami.Icon {
                                    Layout.alignment: Qt.AlignHCenter
                                    width: 48
                                    height: 48
                                    source: modelData.icon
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
                            onTapped: root.triggerApp(modelData.row)
                        }
                    }
                }

                // Grouped KRunner Search Results (search mode: Applications + Files)
                ListView {
                    id: searchList
                    visible: searchInput.text.trim().length > 0
                    Layout.fillWidth: true
                    Layout.fillHeight: true
                    clip: true
                    spacing: 10
                    model: runnerModel

                    delegate: ColumnLayout {
                        id: groupCol
                        required property int index
                        required property string display
                        width: searchList.width
                        spacing: 4

                        readonly property var subModel: runnerModel.modelForRow(index)

                        Text {
                            visible: groupCol.subModel && groupCol.subModel.count > 0
                            text: groupCol.display
                            color: root.fgMuted
                            font.family: "Inter"
                            font.pixelSize: 11
                            font.weight: Font.DemiBold
                            Layout.leftMargin: 6
                        }

                        Repeater {
                            model: groupCol.subModel
                            delegate: Rectangle {
                                id: resultRow
                                required property int index
                                required property string display
                                required property string description
                                required property var decoration
                                Layout.fillWidth: true
                                Layout.preferredHeight: 48
                                radius: 12
                                color: rowHover.hovered ? root.cardHover : root.cardBg
                                Behavior on color { ColorAnimation { duration: 100 } }

                                RowLayout {
                                    anchors.fill: parent
                                    anchors.leftMargin: 12
                                    anchors.rightMargin: 12
                                    spacing: 12

                                    Kirigami.Icon {
                                        width: 28
                                        height: 28
                                        source: resultRow.decoration
                                    }

                                    ColumnLayout {
                                        Layout.fillWidth: true
                                        spacing: 1

                                        Text {
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: resultRow.display
                                            color: root.fgPrimary
                                            font.family: "Inter"
                                            font.pixelSize: 13
                                            font.weight: Font.DemiBold
                                        }

                                        Text {
                                            visible: resultRow.description.length > 0
                                            Layout.fillWidth: true
                                            elide: Text.ElideRight
                                            text: resultRow.description
                                            color: root.fgMuted
                                            font.family: "Inter"
                                            font.pixelSize: 11
                                        }
                                    }

                                    Text {
                                        visible: rowHover.hovered
                                        text: "↵ open"
                                        color: root.accent
                                        font.family: "Inter"
                                        font.pixelSize: 11
                                        font.weight: Font.DemiBold
                                    }
                                }

                                HoverHandler { id: rowHover }
                                TapHandler {
                                    onTapped: root.triggerRunner(groupCol.subModel, resultRow.index)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
