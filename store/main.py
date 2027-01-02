#!/usr/bin/env python3
"""ArcOS Software Center: Flathub apps via flatpak, Windows apps via winget manifests + fuzion-run."""
import hashlib, json, os, random, re, shutil, sys, threading, time, urllib.request
from pathlib import Path
from PySide6.QtCore import QObject, QProcess, Property, Signal, Slot
from PySide6.QtGui import QGuiApplication
from PySide6.QtQml import QQmlApplicationEngine
import import_flathub, import_winget

HERE = Path(__file__).resolve().parent
HOME = Path.home()
DATA = Path(os.environ.get("XDG_DATA_HOME", HOME / ".local/share"))
CACHE = Path(os.environ.get("XDG_CACHE_HOME", HOME / ".cache")) / "arcos/store"
STATE = DATA / "arcos-store.json"
HIDDEN = re.compile(r"usebottles|\bbottles\b|lutris|winetricks|protontricks|protonup|protonplus|playonlinux|q4wine|winezgui|winehq\.|codeweavers", re.I)
MANIFESTS = "https://raw.githubusercontent.com/microsoft/winget-pkgs/master/manifests"

def read_js(path):
    try:
        text = path.read_text(encoding="utf-8")
        return json.JSONDecoder().raw_decode(text[text.index("["):])[0]
    except (OSError, ValueError):
        return []

def pick_installer(pid, version):
    import yaml
    url = f"{MANIFESTS}/{pid[0].lower()}/{pid.replace('.', '/')}/{version}/{pid}.installer.yaml"
    with urllib.request.urlopen(url, timeout=30) as r:
        doc = yaml.load(r, Loader=yaml.BaseLoader)
    found = [{"InstallerType": doc.get("InstallerType", ""), **i} for i in doc["Installers"]]
    for arch in ("x64", "x86", "neutral"):
        for i in found:
            ext = i["InstallerUrl"].split("?")[0].rsplit(".", 1)[-1].lower()
            if i["Architecture"] == arch and ext in ("exe", "msi") and i["InstallerUrl"].startswith("https://"):
                return i["InstallerUrl"], i["InstallerSha256"].lower(), ext
    raise ValueError("no .exe or .msi installer for this app")

def download(app):
    url, digest, ext = pick_installer(app["id"][7:], app["version"])
    folder = CACHE / "installers"
    folder.mkdir(parents=True, exist_ok=True)
    path = folder / (re.sub(r"[^A-Za-z0-9._-]", "_", app["id"][7:]) + "." + ext)
    with urllib.request.urlopen(urllib.request.Request(url, headers={"User-Agent": "winget"}), timeout=60) as r, open(path, "wb") as f:
        shutil.copyfileobj(r, f)
    with open(path, "rb") as f:
        if hashlib.file_digest(f, "sha256").hexdigest() != digest:
            path.unlink()
            raise ValueError("the download didn't match its checksum")
    return path.resolve()

def prefix_for(path):
    # must match how fuzion-run names each program's Windows environment
    safe = re.sub(r"[^A-Za-z0-9._-]", "_", path.stem)[:40]
    return DATA / "fuzion/prefixes" / f"{safe}-{hashlib.sha1(str(path).encode()).hexdigest()[:8]}"

def shortcuts(prefix):
    found = (DATA / "applications/wine").rglob("*.desktop")
    return [p for p in found if str(prefix) in p.read_text(errors="replace") and "unins" not in p.name.lower()]

class Backend(QObject):
    changed = Signal()
    catalogChanged = Signal()
    downloaded = Signal(str, str)
    refreshed = Signal(str)

    def __init__(self):
        super().__init__()
        self.queue, self._message, self.proc, self.flatpaks = [], "", None, set()
        try:
            self.windows = json.loads(STATE.read_text())
        except (OSError, ValueError):
            self.windows = {}
        self.downloaded.connect(self.run_installer)
        self.refreshed.connect(self.load)
        self.load("")
        self.scan()
        old = CACHE / "flathub.js"
        if not old.exists() or time.time() - old.stat().st_mtime > 86400:
            self.reload()

    message = Property(str, lambda s: s._message, notify=changed)
    busy = Property("QStringList", lambda s: [j[1] for j in s.queue], notify=changed)
    installed = Property("QStringList", lambda s: list(s.flatpaks) + list(s.windows), notify=changed)
    featured = Property("QVariantList", lambda s: s._featured, notify=catalogChanged)

    def say(self, text):
        self._message = text
        self.changed.emit()

    @Slot()
    def reload(self):
        self.say("Updating the catalog…")
        def work():
            errors = []
            CACHE.mkdir(parents=True, exist_ok=True)
            for module, name in ((import_flathub, "flathub.js"), (import_winget, "windows.js")):
                module.OUTPUT = str(CACHE / name)
                try:
                    module.main()
                except BaseException as e:
                    errors.append(f"{name}: {e}")
            self.refreshed.emit("; ".join(errors))
        threading.Thread(target=work, daemon=True).start()

    def load(self, error):
        apps = read_js(CACHE / "flathub.js") + read_js(CACHE / "windows.js")
        self.apps = [a for a in apps if not HIDDEN.search(a["id"] + " " + a["name"])]
        top = [a for a in self.apps if not a.get("win") and a.get("icon")][:30]
        self._featured = random.sample(top, min(5, len(top)))
        self.say(error)
        self.catalogChanged.emit()

    @Slot(str, str, int, result="QVariantList")
    def query(self, view, term, limit):
        term = term.lower()
        def match(a):
            if term:
                return term in (a["name"] + " " + a.get("summary", "")).lower()
            if view == "windows":
                return a.get("win", False)
            if view == "linux":
                return not a.get("win")
            if view == "library":
                return a["id"] in self.flatpaks or a["id"] in self.windows
            return a["category"] == view
        return [a for a in self.apps if match(a)][:limit]

    def scan(self):
        p = QProcess(self)
        p.start("flatpak", ["list", "--app", "--columns=application"])
        if p.waitForFinished(10000):
            self.flatpaks = set(bytes(p.readAllStandardOutput()).decode().split())
        self.changed.emit()

    @Slot(str)
    def act(self, app_id):
        if app_id in self.windows:
            entries = shortcuts(Path(self.windows[app_id]))
            if entries:
                QProcess.startDetached("gio", ["launch", str(entries[0])])
        elif app_id in self.flatpaks:
            QProcess.startDetached("flatpak", ["run", app_id])
        else:
            self.add("install", app_id)

    @Slot(str)
    def remove(self, app_id):
        if app_id in self.windows:
            prefix = Path(self.windows.pop(app_id))
            for entry in shortcuts(prefix):
                entry.unlink()
            if prefix.parent == DATA / "fuzion/prefixes":
                shutil.rmtree(prefix, ignore_errors=True)
            STATE.write_text(json.dumps(self.windows))
            self.say("Removed")
        else:
            self.add("uninstall", app_id)

    def add(self, action, app_id):
        if app_id not in [j[1] for j in self.queue]:
            self.queue.append((action, app_id))
            self.changed.emit()
            if len(self.queue) == 1:
                self.next()

    def next(self):
        if not self.queue:
            return
        action, app_id = self.queue[0]
        app = next((a for a in self.apps if a["id"] == app_id), {"id": app_id, "name": app_id})
        self.say(("Installing " if action == "install" else "Removing ") + app["name"])
        if app_id.startswith("winget:"):
            def work():
                try:
                    self.downloaded.emit(str(download(app)), "")
                except Exception as e:
                    self.downloaded.emit("", str(e))
            threading.Thread(target=work, daemon=True).start()
        elif action == "install":
            self.run("flatpak", ["remote-add", "--user", "--if-not-exists", "flathub", "https://dl.flathub.org/repo/flathub.flatpakrepo"],
                     lambda: self.run("flatpak", ["install", "--user", "-y", "--noninteractive", "flathub", app_id], lambda: self.done("Installed")))
        else:
            self.run("flatpak", ["uninstall", "-y", "--noninteractive", app_id], lambda: self.done("Removed"))

    def run(self, program, args, then):
        self.proc = QProcess(self)
        self.proc.setProcessChannelMode(QProcess.ProcessChannelMode.ForwardedChannels)
        self.proc.finished.connect(lambda code, _: then() if code == 0 else self.done(f"{program} failed (code {code})"))
        self.proc.errorOccurred.connect(lambda e: self.done(f"{program} isn't installed") if e == QProcess.ProcessError.FailedToStart else None)
        self.proc.start(program, args)

    def run_installer(self, path, error):
        if error:
            return self.done("Failed: " + error)
        app_id, prefix = self.queue[0][1], prefix_for(Path(path))
        def finished():
            if not shortcuts(prefix):
                return self.done("The installer closed without adding a shortcut")
            self.windows[app_id] = str(prefix)
            STATE.write_text(json.dumps(self.windows))
            self.done("Installed")
        self.say("Follow the Windows installer")
        self.run("fuzion-run", [path], finished)

    def done(self, message):
        self.queue.pop(0)
        self.say(message)
        self.scan()
        self.next()

if __name__ == "__main__":
    app = QGuiApplication(sys.argv)
    app.setDesktopFileName("org.arcos.store")
    backend = Backend()
    engine = QQmlApplicationEngine()
    engine.setInitialProperties({"backend": backend})
    engine.load(HERE / "Main.qml")
    sys.exit(app.exec() if engine.rootObjects() else 1)
