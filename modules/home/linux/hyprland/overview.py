"""A keyboard-accessible overview of the workspaces on the current compositor."""

import fcntl
import json
import os
import subprocess

import gi

gi.require_version("Gdk", "3.0")
gi.require_version("Gtk", "3.0")
gi.require_version("GtkLayerShell", "0.1")
from gi.repository import Gdk, Gtk, GtkLayerShell, Pango


def query(subject):
    return json.loads(subprocess.check_output(["hyprctl", "-j", subject]))


def activate(_button, name):
    selector = name if name.isdecimal() else "name:" + name
    subprocess.run(["hyprctl", "dispatch", "workspace", selector], check=False)
    Gtk.main_quit()


def keypress(_window, event):
    if event.keyval == Gdk.KEY_Escape:
        Gtk.main_quit()
        return True
    return False


def order(ws):
    name = ws["name"]
    return (0, int(name)) if name.isdecimal() else (1, name)


def main():
    # Repeated swipes should never stack multiple keyboard-grabbing surfaces.
    with open(os.path.join(os.environ["XDG_RUNTIME_DIR"], "workspace-overview.lock"), "w") as lock:
        try:
            fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return
        show()


def show():
    spaces = sorted((w for w in query("workspaces") if not w["name"].startswith("special")), key=order)
    clients = sorted(query("clients"), key=lambda c: c["focusHistoryID"])
    active = query("activeworkspace")["name"]
    display = next(m for m in query("monitors") if m["focused"])
    columns = max(1, min(5, int(display["width"] / display["scale"] / 200)))

    window = Gtk.Window()
    GtkLayerShell.init_for_window(window)
    GtkLayerShell.set_namespace(window, "workspace-overview")
    GtkLayerShell.set_layer(window, GtkLayerShell.Layer.OVERLAY)
    GtkLayerShell.set_keyboard_mode(window, GtkLayerShell.KeyboardMode.EXCLUSIVE)
    window.connect("key-press-event", keypress)
    window.connect("destroy", Gtk.main_quit)
    css = Gtk.CssProvider()
    css.load_from_data(b"""
        window { background: #11111b; border: 1px solid #45475a; border-radius: 18px; }
        button { background: #1e1e2e; border: 2px solid transparent; border-radius: 12px;
                 color: #cdd6f4; padding: 14px; box-shadow: none; text-shadow: none; }
        button:hover { background: #313244; }
        button:focus { border-color: #b4befe; outline: none; }
        #current { color: #a6e3a1; }
        #number { font-weight: bold; font-size: 20px; }
    """)
    Gtk.StyleContext.add_provider_for_screen(window.get_screen(), css, 800)
    grid = Gtk.Grid(column_spacing=8, row_spacing=8, column_homogeneous=True, row_homogeneous=True)
    grid.set_border_width(18)
    window.add(grid)
    for i, space in enumerate(spaces):
        name = space["name"]
        apps = [c["class"].split(".")[-1] for c in clients if c["mapped"] and c["workspace"]["name"] == name]
        button = Gtk.Button()
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        heading = Gtk.Label(label=name, xalign=0, name="number")
        detail = Gtk.Label(label=" · ".join(apps) or "Empty", xalign=0)
        detail.set_width_chars(17)
        detail.set_ellipsize(Pango.EllipsizeMode.END)
        box.add(heading)
        box.add(detail)
        button.add(box)
        button.connect("clicked", activate, name)
        grid.attach(button, i % columns, i // columns, 1, 1)
        if name == active:
            button.set_name("current")
            window.set_focus(button)
    window.show_all()
    Gtk.main()


if __name__ == "__main__":
    main()
