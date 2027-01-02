// The ArcOS taskbar. This replaces Plasma's own "default panel" definition,
// so Plasma builds this one on first start and never creates a second bar.
var panel = new Panel;
panel.location = "bottom";
panel.height = 56;
panel.floating = true;
panel.lengthMode = "fill";
panel.opacity = "translucent";   // frosted; "opaque" gives the solid variant
panel.hiding = "none";
panel.alignment = "center";

var launcher = panel.addWidget("org.arcos.launcher");
launcher.globalShortcut = "Alt+F1";
panel.addWidget("org.kde.plasma.panelspacer");
var tasks = panel.addWidget("org.kde.plasma.icontasks");
tasks.currentConfigGroup = ["General"];
tasks.writeConfig("launchers", [
    "applications:org.kde.dolphin.desktop",
    "applications:chromium.desktop",
    "applications:org.kde.konsole.desktop",
    "applications:org.arcos.settings.desktop"
]);
panel.addWidget("org.kde.plasma.panelspacer");
panel.addWidget("org.arcos.livebar");
panel.addWidget("org.arcos.notifications");
panel.addWidget("org.arcos.controlcenter");
