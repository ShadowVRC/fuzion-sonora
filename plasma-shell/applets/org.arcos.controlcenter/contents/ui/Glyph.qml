import QtQuick
import org.kde.kirigami as Kirigami

// One of the ArcOS line icons, tinted; their faded parts stay faded.
Kirigami.Icon {
    property string name
    implicitWidth: 20
    implicitHeight: 20
    isMask: true
    source: Qt.resolvedUrl("../icons/" + name + ".svg")
}
