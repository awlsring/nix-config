"""Transient, pointer-transparent activity feedback. No history or polling."""
import sys
from pathlib import Path

from panel import Gio, GLib, Gtk, Layer, Pango, label, stack


class Island:
    def __init__(self, css, duration):
        win = self.win = Gtk.Window()
        win.set_resizable(False)
        win.set_default_size(1, 1)
        Layer.init_for_window(win)
        Layer.set_namespace(win, "ched-activity")
        Layer.set_layer(win, Layer.Layer.OVERLAY)
        Layer.set_keyboard_mode(win, Layer.KeyboardMode.NONE)
        Layer.set_anchor(win, Layer.Edge.TOP, True)
        Layer.set_margin(win, Layer.Edge.TOP, 8)
        Layer.set_exclusive_zone(win, 0)
        win.set_visual(win.get_screen().get_rgba_visual())
        win.connect("map", lambda w: w.get_window().set_pass_through(True))
        provider = Gtk.CssProvider()
        provider.load_from_path(css)
        Gtk.StyleContext.add_provider_for_screen(win.get_screen(), provider, 800)
        self.reveal = Gtk.Revealer()
        self.reveal.set_valign(Gtk.Align.START)
        win.set_size_request(-1, 60)
        self.reveal.set_transition_type(Gtk.RevealerTransitionType.SLIDE_DOWN)
        self.reveal.set_transition_duration(duration)
        self.reveal.connect("notify::child-revealed", self.transition)
        win.add(self.reveal)
        card = Gtk.Box(name="activity", spacing=12)
        self.reveal.add(card)
        self.icon = label("")
        card.pack_start(self.icon, False, False, 0)
        lines = stack(1)
        card.pack_start(lines, True, True, 0)
        self.title = label("", "activity-title")
        self.detail = label("", "activity-detail")
        for line in (self.title, self.detail):
            line.set_ellipsize(Pango.EllipsizeMode.END)
            line.set_max_width_chars(36)
            line.set_single_line_mode(True)
            lines.add(line)
        self.timer = None

    def transition(self, revealer, _):
        if not revealer.get_reveal_child() and not revealer.get_child_revealed():
            self.win.hide()

    def dismiss(self):
        self.timer = None
        self.reveal.set_reveal_child(False)
        return False

    def show(self, glyph, title, detail, tone="mint"):
        if self.timer:
            GLib.source_remove(self.timer)
        self.icon.set_name("activity-" + tone)
        self.icon.set_text(glyph)
        self.title.set_text(title)
        self.detail.set_text(detail)
        self.win.show_all()
        self.reveal.set_reveal_child(True)
        self.timer = GLib.timeout_add(2900, self.dismiss)


PROPERTIES = "org.freedesktop.DBus.Properties"
PLAYER = "org.mpris.MediaPlayer2.Player"
DEVICE = "org.bluez.Device1"
MANAGER = "org.freedesktop.systemd1.Manager"


class Events:
    def __init__(self, island):
        self.show = island.show
        self.last_track = None
        self.session = Gio.bus_get_sync(Gio.BusType.SESSION)
        self.system = Gio.bus_get_sync(Gio.BusType.SYSTEM)
        for bus, sender, interface in (
            (self.system, "org.bluez", DEVICE),
            (self.session, None, PLAYER),
            (self.session, "org.bluez.obex", "org.bluez.obex.Transfer1"),
        ):
            bus.signal_subscribe(sender, PROPERTIES, "PropertiesChanged", None,
                                 interface, Gio.DBusSignalFlags.NONE, self.changed)
        for signal in ("UnitNew", "UnitRemoved"):
            self.session.signal_subscribe("org.freedesktop.systemd1", MANAGER, signal,
                                          None, "desktop-recording.service",
                                          Gio.DBusSignalFlags.NONE, self.recording)
        self.session.call("org.freedesktop.systemd1", "/org/freedesktop/systemd1",
                          MANAGER, "Subscribe", None, None, Gio.DBusCallFlags.NONE,
                          2000, None, None)
        downloads = GLib.get_user_special_dir(GLib.UserDirectory.DIRECTORY_DOWNLOAD)
        if downloads and Path(downloads).is_dir():
            self.monitor = Gio.File.new_for_path(downloads).monitor_directory(
                Gio.FileMonitorFlags.WATCH_MOVES, None)
            self.monitor.connect("changed", self.download)

    def recording(self, bus, sender, path, interface, signal, params):
        if signal == "UnitNew":
            self.show("", "Recording screen", "Super + Shift + 5 to stop", "coral")
        else:
            self.show("", "Recording ended", "Check Videos")

    def download(self, monitor, old, new, event):
        if event == Gio.FileMonitorEvent.RENAMED and new:
            partial = (".crdownload", ".part")
            if old.get_basename().endswith(partial) and not new.get_basename().endswith(partial):
                self.show("", "Download complete", "Downloads", "blue")

    def changed(self, bus, sender, path, interface, signal, params):
        kind, change, _ = params.unpack()
        if kind == PLAYER:
            if not {"Metadata", "PlaybackStatus"}.intersection(change):
                return
        elif kind == DEVICE:
            if "Connected" not in change:
                return
        else:
            if change.get("Status") == "complete":
                self.show("", "Transfer complete", "Bluetooth")
            return
        bus.call(sender, path, PROPERTIES, "GetAll", GLib.Variant("(s)", (kind,)),
                 GLib.VariantType.new("(a{sv})"), Gio.DBusCallFlags.NONE, 1500,
                 None, self.properties, (kind, sender))

    def properties(self, bus, result, context):
        try:
            data, = bus.call_finish(result).unpack()
        except GLib.Error:
            return  # A player or device may disappear between signal and reply.
        kind, sender = context
        if kind == DEVICE:
            state = "Connected" if data.get("Connected") else "Disconnected"
            self.show("", data.get("Alias") or "Bluetooth device", state, "blue")
            return
        meta = data.get("Metadata", {})
        title = meta.get("xesam:title")
        artist = ", ".join(meta.get("xesam:artist", []))
        track = (sender, title, artist)
        if data.get("PlaybackStatus") == "Playing" and title and track != self.last_track:
            self.last_track = track
            self.show("", title, artist or "Now playing")


if __name__ == "__main__":
    island = Island(sys.argv[1], int(sys.argv[2]))
    if "--preview" in sys.argv:
        island.show("", "Now playing", "Activity preview")
        GLib.timeout_add(3550, Gtk.main_quit)
    else:
        events = Events(island)
    Gtk.main()
