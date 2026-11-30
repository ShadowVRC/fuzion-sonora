// Menus.qml - lets any ArcShell component open the context menu on a screen.
//   Menus.show(screenName, x, y, mode, items)
//   mode "above":  the menu sits above (x, y), centred on x (taskbar icons and bar)
//   mode "cursor": the menu opens at (x, y) and flips if it would leave the screen (desktop)
//   items: [{ text, run, enabled, danger, separator, header, icon }]
pragma Singleton
import QtQuick
import Quickshell

Singleton {
    signal requested(string screenName, real x, real y, string mode, var items)
    function show(screenName, x, y, mode, items) {
        requested(screenName, x, y, mode, items);
    }
}
