// ArcOS volume and brightness pop-up. Same properties as Plasma 6.8's Osd.qml, which plasmashell sets.
import QtQuick
import org.kde.plasma.workspace.osd

OsdWindow {
    property alias timeout: osd.timeout
    property alias osdValue: osd.osdValue
    property alias osdMaxValue: osd.osdMaxValue
    property alias osdAdditionalText: osd.osdAdditionalText
    property alias icon: osd.icon
    property alias showingProgress: osd.showingProgress

    width: mainItem.implicitWidth + leftPadding + rightPadding
    height: mainItem.implicitHeight + topPadding + bottomPadding

    mainItem: OsdItem {
        id: osd
    }
}
