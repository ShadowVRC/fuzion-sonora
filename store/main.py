#!/usr/bin/env python3
"""ArcOS Software Center: Linux apps from Flathub, native Qt Quick interface."""
import json, os, re, sys, threading, time
from pathlib import Path
from PySide6.QtCore import QObject, QProcess, Signal, Slot
from PySide6.QtGui import QGuiApplication
from PySide6.QtQml import QQmlApplicationEngine
import import_flathub

HERE = Path(__file__).resolve().parent
CACHE = Path(os.environ.get("XDG_CACHE_HOME", Path.home() / ".cache")) / "arcos/store/flathub.js"
HIDDEN = re.compile(r"usebottles|bottles|lutris|winetricks|protontricks|protonup|protonplus|playonlinux|q4wine|winezgui|\.wine", re.I)
REMOTE = "https://dl.flathub.org/repo/flathub.flatpakrepo"

class Backend(QObject):
    state = Signal(str)
    refreshed = Signal(str)

    def __init__(self):
        super().__init__()
        self.apps, self.installed, self.updates, self.queue = [], [], [], []
        self.message, self.proc = "", None
        self.refreshed.connect(self.load)

    def push(self, catalog=False):
        data = {"installed": self.installed, "updates": self.updates,
                "queue": [job[1] for job in self.queue], "message": self.message}
        if catalog:
            data["apps"] = self.apps
        self.state.emit(json.dumps(data))

    @Slot()
    def ready(self):
        self.load("")
        self.scan()
        if not CACHE.exists() or time.time() - CACHE.stat().st_mtime > 86400:
            self.reload()

    @Slot()
    def reload(self):
        self.message = "Updating the catalog…"
        self.push()
        def work():
            try:
                CACHE.parent.mkdir(parents=True, exist_ok=True)
                import_flathub.OUTPUT = str(CACHE)
                import_flathub.main()
                self.refreshed.emit("")
            except BaseException as e:
                self.refreshed.emit(f"Couldn't update the catalog: {e}")
        threading.Thread(target=work, daemon=True).start()

    def load(self, message):
        try:
            text = CACHE.read_text(encoding="utf-8")
            apps = json.JSONDecoder().raw_decode(text[text.index("["):])[0]
            self.apps = [a for a in apps if not HIDDEN.search(a["id"])]
        except (OSError, ValueError):
            pass
        self.message = message
        self.push(catalog=True)

    def flatpak(self, args, then):
        proc = QProcess(self)
        proc.finished.connect(lambda code, _: then(code, bytes(proc.readAllStandardOutput()).decode(errors="replace")))
        proc.errorOccurred.connect(lambda e: then(-1, "") if e == QProcess.ProcessError.FailedToStart else None)
        proc.start("flatpak", args)
        return proc

    def scan(self):
        def listed(attr, code, out):
            if code == 0:
                setattr(self, attr, out.split())
                self.push()
        self.flatpak(["list", "--app", "--columns=application"], lambda c, o: listed("installed", c, o))
        self.flatpak(["remote-ls", "--updates", "--app", "--columns=application"], lambda c, o: listed("updates", c, o))

    @Slot(str)
    def launch(self, app_id):
        QProcess.startDetached("flatpak", ["run", app_id])

    @Slot(str, str)
    def act(self, action, app_id):
        if action in ("install", "update", "uninstall") and app_id not in [j[1] for j in self.queue]:
            self.queue.append((action, app_id))
            if len(self.queue) == 1:
                self.next()
            self.push()

    @Slot(str)
    def cancel(self, app_id):
        if self.queue and self.queue[0][1] == app_id:
            if self.proc:
                self.proc.terminate()
        else:
            self.queue = [j for j in self.queue if j[1] != app_id]
            self.push()

    def next(self):
        if not self.queue:
            return
        action, app_id = self.queue[0]
        name = next((a["name"] for a in self.apps if a["id"] == app_id), app_id)
        verb = {"install": "Installing", "update": "Updating", "uninstall": "Removing"}[action]
        self.message = f"{verb} {name}…"
        def done(code, _):
            self.queue.pop(0)
            self.proc = None
            self.message = "" if code == 0 else f"{verb} {name} didn't finish"
            self.scan()
            self.next()
            self.push()
        args = [action, "-y", "--noninteractive"]
        args += ["--user", "flathub", app_id] if action == "install" else [app_id]
        def start(*_):
            self.proc = self.flatpak(args, done)
        if action == "install":
            self.proc = self.flatpak(["remote-add", "--user", "--if-not-exists", "flathub", REMOTE], lambda c, o: start() if c == 0 else done(c, o))
        else:
            start()

if __name__ == "__main__":
    app = QGuiApplication(sys.argv)
    app.setDesktopFileName("org.arcos.store")
    backend = Backend()
    engine = QQmlApplicationEngine()
    engine.setInitialProperties({"api": backend})
    engine.load(HERE / "Main.qml")
    sys.exit(app.exec() if engine.rootObjects() else 1)
