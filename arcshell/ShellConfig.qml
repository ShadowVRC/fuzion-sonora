// ShellConfig.qml - ArcShell's own saved preferences: ~/.config/arcos/shell.json
// (display and system settings stay in ui.json, which arcos-ui owns).
pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    // Desktop entry ids. Edit shell.json to change the defaults until the Settings page exists.
    property var pinned: file.adapter.pinned
    property var recent: file.adapter.recent

    function pin(id) {
        if (!id)
            return;
        const cur = Array.from(file.adapter.pinned);
        if (cur.indexOf(id) < 0) {
            cur.push(id);
            file.adapter.pinned = cur;
        }
    }
    function unpin(id) {
        file.adapter.pinned = Array.from(file.adapter.pinned).filter(p => p !== id);
    }
    function pushRecent(id) {
        if (!id)
            return;
        const old = Array.from(file.adapter.recent);
        const next = [id].concat(old.filter(r => r !== id)).slice(0, 8);
        file.adapter.recent = next;
    }

    FileView {
        id: file
        path: Quickshell.env("HOME") + "/.config/arcos/shell.json"
        watchChanges: true
        onFileChanged: reload()
        onAdapterUpdated: writeAdapter()

        adapter: JsonAdapter {
            property list<string> pinned: [
                "org.gnome.Nautilus",
                "chromium",
                "foot",
                "net.nokyan.Resources",
                "arcos-settings"
            ]
            property list<string> recent: []
        }
    }
}
