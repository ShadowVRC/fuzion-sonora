#!/usr/bin/env python3
"""First-start setup: shows the ArcOS setup page full screen and passes its requests to the system."""
import json
import os
import subprocess
import threading

import gi

gi.require_version("Gtk", "4.0")
gi.require_version("WebKit", "6.0")
from gi.repository import Gdk, GLib, Gtk, WebKit  # noqa: E402

PAGE_DIR = os.environ.get("ARCOS_SETUP_DIR", "/usr/share/arcos/setup")
HELPER = ["sudo", "-n", "/usr/local/bin/arcos-setup-helper"]


def preview_keyboard(layout, variant):
    """Change the layout of this setup session only; KWin picks it up at once."""
    latin = layout in ("us", "gb", "de", "fr")
    layouts, variants = (layout, variant) if latin else ("us," + layout, "," + variant)
    for key, value in (("Use", "true"), ("LayoutList", layouts), ("VariantList", variants),
                       ("Options", "grp:alt_shift_toggle"), ("ResetOldOptions", "true")):
        subprocess.run(["kwriteconfig6", "--notify", "--file", "kxkbrc", "--group", "Layout", "--key", key, value],
                       check=False)


def handle(message):
    if message.get("cmd") == "preview":
        preview_keyboard(str(message.get("layout", "us")), str(message.get("variant", "")))
        return {}
    p = subprocess.run(HELPER, input=json.dumps(message), capture_output=True, text=True, timeout=180)
    try:
        return json.loads(p.stdout.strip().splitlines()[-1])
    except (ValueError, IndexError):
        return {"error": (p.stderr or "The system did not answer.").strip()[-200:]}


def on_message(_manager, value, reply):
    message, context = json.loads(value.to_string()), value.get_context()

    def work():
        try:
            answer = handle(message)
        except (OSError, subprocess.SubprocessError) as exc:
            answer = {"error": str(exc)}

        def send():
            reply.return_value(value.__class__.new_string(context, json.dumps(answer)))
            return False
        GLib.idle_add(send)
    threading.Thread(target=work, daemon=True).start()
    return True


def activate(app):
    manager = WebKit.UserContentManager()
    manager.connect("script-message-with-reply-received::arcos", on_message)
    manager.register_script_message_handler_with_reply("arcos", None)
    with open(os.path.join(PAGE_DIR, "bridge.js"), encoding="utf-8") as f:
        manager.add_script(WebKit.UserScript.new(f.read(), WebKit.UserContentInjectedFrames.TOP_FRAME,
                                                 WebKit.UserScriptInjectionTime.END, None, None))
    view = WebKit.WebView(user_content_manager=manager)
    view.connect("context-menu", lambda *_: True)
    black = Gdk.RGBA()
    black.parse("#000000")
    view.set_background_color(black)   # no white flash after the boot animation
    css = Gtk.CssProvider()
    css.load_from_string("window { background: #000; }")   # also before the page has drawn
    Gtk.StyleContext.add_provider_for_display(Gdk.Display.get_default(), css,
                                              Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
    view.load_uri(GLib.filename_to_uri(os.path.join(PAGE_DIR, "arcos-setup.html"), None))
    window = Gtk.ApplicationWindow(application=app, title="ArcOS Setup")
    window.set_decorated(False)
    window.connect("close-request", lambda *_: True)   # setup cannot be closed
    window.set_child(view)
    window.set_default_size(1280, 800)
    window.fullscreen()
    window.present()


if __name__ == "__main__":
    application = Gtk.Application(application_id="org.arcos.setup")
    application.connect("activate", activate)
    application.run([])
