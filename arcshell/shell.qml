// shell.qml - ArcShell entry point. Start with: qs -c ArcShell
import QtQuick
import Quickshell
import Quickshell.Io

ShellRoot {
    // One taskbar per screen
    Variants {
        model: Quickshell.screens
        Taskbar {}
    }

    // Desktop surface (right-click menu) and the context menu window, one per screen
    Variants {
        model: Quickshell.screens
        Desktop {}
    }
    Variants {
        model: Quickshell.screens
        ContextMenu {}
    }

    // Arc Search / launcher (one window, shown on the focused screen)
    ArcSearch {
        id: search
    }

    // Called from Hyprland key bindings:  qs -c ArcShell ipc call search toggle
    IpcHandler {
        target: "search"
        function toggle(): void { search.toggle("search"); }
        function apps(): void { search.toggle("apps"); }
        function close(): void { search.close(); }
    }
}
