"""Waybar quick controls on ched."""
import json
import os
import shutil
import subprocess
import sys

import gi

gi.require_version("Gtk", "3.0")
gi.require_version("Gdk", "3.0")
gi.require_version("GtkLayerShell", "0.1")
from gi.repository import Gdk, Gio, GLib, Gtk, GtkLayerShell as Layer, Pango


def stack(gap=8):
    return Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=gap)


def label(text, name="", align=0):
    return Gtk.Label(label=text, name=name, xalign=align)


def row(icon, title, action, callback, active=False):
    button = Gtk.Button(name="active" if active else "row")
    line = Gtk.Box(spacing=10)
    glyph = label(icon, "glyph", 0.5)
    button.glyph = glyph
    glyph.set_size_request(24, -1)
    line.add(glyph)
    title = label(" ".join(title.split()))
    title.set_max_width_chars(1)
    title.set_ellipsize(Pango.EllipsizeMode.END)
    line.pack_start(title, True, True, 0)
    button.action_label = label(action, "action")
    line.add(button.action_label)
    button.add(line)
    button.connect("clicked", lambda _: callback())
    return button


class Panel:
    def __init__(self, title, icon, settings):
        self.window = win = Gtk.Window()
        Layer.init_for_window(win)
        Layer.set_namespace(win, "waybar-panel")
        Layer.set_layer(win, Layer.Layer.OVERLAY)
        # Respect the bar's reserved area so its icons still receive input.
        Layer.set_exclusive_zone(win, 0)
        # Taking focus while the pointer is still on Waybar generates a
        # synthetic leave, then an enter on dismissal, in a continuous loop.
        hover = "--hover" in sys.argv
        Layer.set_keyboard_mode(win, Layer.KeyboardMode.NONE if hover else Layer.KeyboardMode.ON_DEMAND)
        for edge in (Layer.Edge.TOP, Layer.Edge.BOTTOM, Layer.Edge.LEFT, Layer.Edge.RIGHT):
            Layer.set_anchor(win, edge, True)
        win.connect("destroy", Gtk.main_quit)
        win.connect("key-press-event", self.key)
        win.connect("focus-out-event", self.dismiss)
        overlay = Gtk.Overlay()
        win.add(overlay)
        backdrop = Gtk.EventBox(visible_window=False)
        backdrop.add_events(Gdk.EventMask.BUTTON_PRESS_MASK)
        backdrop.connect("button-press-event", self.dismiss)
        overlay.add(backdrop)
        css = Gtk.CssProvider()
        css.load_from_path(sys.argv[1])
        Gtk.StyleContext.add_provider_for_screen(win.get_screen(), css, 800)
        self.box = box = stack(12)
        box.set_name("panel")
        box.set_halign(Gtk.Align.END)
        box.set_valign(Gtk.Align.START)
        box.set_size_request(396, -1)
        # Give the card its own input area, including the spaces between buttons.
        position = {"playing": Gtk.Align.START,
                    "calendar": Gtk.Align.CENTER, "weather": Gtk.Align.CENTER}.get(sys.argv[2], Gtk.Align.END)
        card = Gtk.EventBox(visible_window=True, halign=position, valign=Gtk.Align.START)
        card.set_margin_start(12)
        card.set_margin_top(10)
        card.set_margin_end(12)
        card.add(box)
        overlay.add_overlay(card)
        if hover:
            self.over_icon = True
            self.over_card = False
            self.close_timer = None
            card.add_events(Gdk.EventMask.ENTER_NOTIFY_MASK | Gdk.EventMask.LEAVE_NOTIFY_MASK)
            card.connect("enter-notify-event", self.crossing, True)
            card.connect("leave-notify-event", self.crossing, False)
            GLib.io_add_watch(0, GLib.PRIORITY_DEFAULT, GLib.IO_IN | GLib.IO_HUP, self.icon_event)
        self.header = header = Gtk.Box(spacing=12)
        box.add(header)
        badge = label(icon, "hero", 0.5)
        badge.set_size_request(44, 44)
        header.add(badge)
        titles = stack(2)
        titles.add(label(title, "title"))
        self.subtitle = label("", "subtitle")
        self.subtitle.set_max_width_chars(28)
        self.subtitle.set_ellipsize(Pango.EllipsizeMode.END)
        titles.add(self.subtitle)
        header.pack_start(titles, True, True, 0)
        self.body = stack()
        box.add(self.body)
        self.warning = label("", "warning")
        self.warning.set_line_wrap(True)
        self.warning.set_max_width_chars(40)
        self.warning.set_no_show_all(True)
        box.add(self.warning)
        if settings:
            text = {"missioncenter": "Open Mission Center", "gnome-calendar": "Open Calendar"}
            self.add_footer(row("", text.get(settings, title + " settings"), "", lambda: self.launch(settings)))

    def add_footer(self, footer):
        footer.set_name("footer")
        self.box.add(footer)

    def icon_event(self, fd, condition):
        # The Waybar module owns this connection for one popup at a time.
        data = os.read(fd, 256)
        if not data or condition & GLib.IO_HUP:
            self.dismiss()
            return False
        self.over_icon = data.endswith(b"+")
        self.update_hover()
        return True

    def crossing(self, widget, event, inside):
        if event.detail != Gdk.NotifyType.INFERIOR:
            self.over_card = inside
            if inside and Layer.get_keyboard_mode(self.window) == Layer.KeyboardMode.NONE:
                Layer.set_keyboard_mode(self.window, Layer.KeyboardMode.ON_DEMAND)
            self.update_hover()
        return False

    def update_hover(self):
        if self.close_timer:
            GLib.source_remove(self.close_timer)
            self.close_timer = None
        if not self.over_icon and not self.over_card:
            # Give the pointer time to cross the gap between bar and card.
            self.close_timer = GLib.timeout_add(360, self.leave)

    def leave(self):
        if getattr(self, "dragging", False) or getattr(self, "busy", False):
            return True
        self.close_timer = None
        self.dismiss()
        return False

    def device_list(self):
        # Bound both dimensions independently of device names and scan results.
        scroll = Gtk.ScrolledWindow()
        scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        scroll.set_min_content_height(318)
        scroll.set_max_content_height(318)
        content = stack(6)
        scroll.add(content)
        self.body.add(scroll)
        return content

    def key(self, win, event):
        if event.keyval == Gdk.KEY_Escape:
            win.destroy()
            return True
        return False

    def dismiss(self, *_):
        self.window.destroy()
        return True

    def launch(self, program):
        subprocess.Popen([program])
        self.window.destroy()

    def warn(self, message=""):
        self.warning.set_text(message)
        self.warning.set_visible(bool(message))


ADAPTER = "org.bluez.Adapter1"
DEVICE = "org.bluez.Device1"
ICONS = {"audio-headphones": "", "audio-headset": "", "audio-card": "",
         "input-keyboard": "", "input-mouse": "󰍽", "phone": "",
         "computer": "", "input-gaming": ""}


def prop(proxy, name, default=None):
    value = proxy.get_cached_property(name)
    return value.unpack() if value is not None else default


def set_bool(proxy, name, enabled, done):
    params = GLib.Variant("(ssv)", (proxy.get_interface_name(), name, GLib.Variant("b", enabled)))
    call(proxy, "org.freedesktop.DBus.Properties.Set", done, params)


def call(proxy, method, done, params=None):
    def finish(source, result):
        try:
            source.call_finish(result)
        except GLib.Error as error:
            print(error.message, file=sys.stderr)
            done(error)
        else:
            done(None)
    proxy.call(method, params, Gio.DBusCallFlags.NONE, 45000, None, finish)


class Battery(Panel):
    states = {1: "Charging", 2: "On battery", 3: "Empty", 4: "Fully charged",
              5: "Charging paused", 6: "Pending discharge"}
    modes = [("power-saver", "Power Saver", ""), ("balanced", "Balanced", ""),
             ("performance", "Performance", "")]

    def __init__(self):
        super().__init__("Battery", "", None)
        self.percent = label("", "charge")
        self.header.add(self.percent)
        self.gauge = Gtk.ProgressBar()
        self.body.add(self.gauge)
        usage = Gtk.Box()
        self.estimate = label("", "subtitle")
        self.rate = label("", "subtitle")
        usage.pack_start(self.estimate, True, True, 0)
        usage.add(self.rate)
        self.body.add(usage)
        self.stats = Gtk.Box()
        self.health = label("")
        self.cycles = label("")
        self.stats.pack_start(self.health, True, True, 0)
        self.stats.add(self.cycles)
        self.add_footer(self.stats)

        # The Framework pack reports health and cycles on the physical device.
        self.pack = self.proxy("org.freedesktop.UPower",
                               "/org/freedesktop/UPower/devices/battery_BAT1",
                               "org.freedesktop.UPower.Device")
        if not prop(self.pack, "IsPresent"):
            self.pack = self.proxy("org.freedesktop.UPower",
                                   "/org/freedesktop/UPower/devices/DisplayDevice",
                                   "org.freedesktop.UPower.Device")
        self.pack.connect("g-properties-changed", self.update_charge)
        self.update_charge()

        self.profiles = self.proxy("org.freedesktop.UPower.PowerProfiles",
                                   "/org/freedesktop/UPower/PowerProfiles",
                                   "org.freedesktop.UPower.PowerProfiles")
        available = {p["Profile"] for p in prop(self.profiles, "Profiles", [])}
        if not available:
            self.warn("Power profiles unavailable.")
            return
        self.body.add(label("Power mode", "section"))
        self.buttons = {}
        for key, title, icon in self.modes:
            if key in available:
                button = row(icon, title, "", lambda mode=key: self.select(mode))
                self.body.add(button)
                self.buttons[key] = button
        self.profiles.connect("g-properties-changed", self.update_mode)
        self.update_mode()

    @staticmethod
    def proxy(service, path, interface):
        return Gio.DBusProxy.new_for_bus_sync(Gio.BusType.SYSTEM, Gio.DBusProxyFlags.NONE,
                                              None, service, path, interface, None)

    def update_charge(self, *_):
        level = prop(self.pack, "Percentage", -1)
        state = prop(self.pack, "State")
        self.subtitle.set_text(self.states.get(state, "Status unavailable"))
        self.percent.set_text(f"{level:.0f}%" if level >= 0 else "—")
        self.gauge.set_fraction(max(0, min(100, level)) / 100)
        self.gauge.set_name("charge-low" if state == 2 and level <= 20 else "charge-bar")
        seconds = prop(self.pack, "TimeToFull" if state == 1 else "TimeToEmpty", 0)
        estimate = ""
        if state in (1, 2):
            estimate = "Estimating time…"
            if seconds > 0:
                hours, minutes = divmod(max(1, round(seconds / 60)), 60)
                duration = (f"{hours}h " if hours else "") + f"{minutes}m"
                estimate = "About " + duration + (" to full" if state == 1 else " left")
        self.estimate.set_text(estimate)
        watts = prop(self.pack, "EnergyRate", 0)
        self.rate.set_text(f"{watts:.1f} W" if watts > 0 and state in (1, 2) else "")
        health = prop(self.pack, "Capacity", 0)
        cycles = prop(self.pack, "ChargeCycles", -1)
        self.health.set_text(f"Health   {health:.0f}%" if health > 0 else "")
        self.cycles.set_text(f"Cycles   {cycles}" if cycles >= 0 else "")

    def update_mode(self, *_):
        active = prop(self.profiles, "ActiveProfile")
        for mode, button in self.buttons.items():
            button.set_name("active" if mode == active else "row")
            button.action_label.set_text("✓" if mode == active else "")

    def select(self, mode):
        if mode == prop(self.profiles, "ActiveProfile"):
            return
        self.body.set_sensitive(False)

        def done(error):
            self.body.set_sensitive(True)
            self.warn("Couldn’t change power mode." if error else "")
            self.update_mode()

        params = GLib.Variant("(ssv)", (self.profiles.get_interface_name(), "ActiveProfile",
                                      GLib.Variant("s", mode)))
        call(self.profiles, "org.freedesktop.DBus.Properties.Set", done, params)


class Bluetooth(Panel):
    def __init__(self):
        super().__init__("Bluetooth", "", "overskride")
        self.manager = Gio.DBusObjectManagerClient.new_for_bus_sync(
            Gio.BusType.SYSTEM, Gio.DBusObjectManagerClientFlags.NONE, "org.bluez", "/",
            None, None, None)
        self.adapter = next((obj.get_interface(ADAPTER) for obj in self.manager.get_objects()
                             if obj.get_interface(ADAPTER)), None)
        if not self.adapter:
            self.subtitle.set_text("No adapter available")
            return
        self.power = Gtk.Switch(valign=Gtk.Align.CENTER)
        self.power.connect("state-set", self.toggle)
        self.header.add(self.power)
        self.busy = None
        self.scanning = False
        self.previous = None
        devices = self.device_list()
        self.saved = stack(5)
        self.nearby = stack(5)
        devices.add(self.saved)
        devices.add(label("Nearby devices", "section"))
        devices.add(self.nearby)
        self.unnamed = Gtk.Button(name="more")
        self.unnamed.set_no_show_all(True)
        self.unnamed.connect("clicked", self.toggle_unnamed)
        self.show_unnamed = False
        devices.add(self.unnamed)
        self.refresh()
        GLib.timeout_add(900, self.refresh)

    def toggle_unnamed(self, _):
        self.show_unnamed = not self.show_unnamed
        self.refresh()

    def toggle(self, switch, enabled):
        if prop(self.adapter, "Powered") != enabled:
            switch.set_sensitive(False)
            set_bool(self.adapter, "Powered", enabled, self.finished)
        return False

    def finished(self, error):
        self.busy = None
        self.power.set_sensitive(True)
        self.warn("Couldn’t complete that action. Try again or open Bluetooth settings for PIN pairing." if error else "")
        self.refresh()

    def activate(self, device):
        self.busy = device.get_object_path()
        self.warn()
        self.refresh()

        def connect(error):
            if error or prop(device, "Connected"):
                self.finished(error)
            else:
                call(device, "Connect", self.finished)

        def paired(error):
            if error:
                self.finished(error)
            else:
                set_bool(device, "Trusted", True, connect)

        if prop(device, "Connected"):
            call(device, "Disconnect", self.finished)
        elif prop(device, "Paired"):
            connect(None)
        else:
            call(device, "Pair", paired)

    def scan_started(self, error):
        if error:
            self.scanning = False
            self.warn("Scan unavailable. Reopen the panel to retry.")

    def refresh(self):
        on = prop(self.adapter, "Powered", False)
        if self.power.get_sensitive():
            self.power.set_active(on)
        # BlueZ ties discovery to our D-Bus connection and releases it on exit.
        if on and not self.scanning and not self.warning.get_visible():
            self.scanning = True
            call(self.adapter, "StartDiscovery", self.scan_started)
        if not on:
            self.scanning = False
        devices = {}
        unnamed = 0
        for obj in self.manager.get_objects():
            device = obj.get_interface(DEVICE)
            if not device or prop(device, "Adapter") != self.adapter.get_object_path():
                continue
            saved = prop(device, "Paired") or prop(device, "Connected")
            if not saved and (not on or prop(device, "RSSI") is None):
                continue
            if not saved and not prop(device, "Name"):
                unnamed += 1
                if not self.show_unnamed:
                    continue
            name = prop(device, "Alias") or prop(device, "Address")
            key = (not saved, not prop(device, "Connected"), not bool(prop(device, "Name")),
                   name, obj.get_object_path(), prop(device, "Icon", ""))
            devices[key] = device
        self.unnamed.set_visible(unnamed > 0)
        verb = "Hide" if self.show_unnamed else "Show"
        self.unnamed.set_label(f"{verb} unnamed devices ({unnamed})")
        connected = sum(not k[1] for k in devices)
        subtitle = f"{connected} connected" if connected else "On"
        if on and prop(self.adapter, "Discovering"):
            subtitle += "   ·   Scanning nearby…"
        self.subtitle.set_text(subtitle if on else "Off")
        snapshot = (on, self.busy, sorted(devices))
        if snapshot == self.previous:
            return True
        self.previous = snapshot
        focus = self.window.get_focus()
        focused_path = getattr(focus, "device_path", None)
        for group in (self.saved, self.nearby):
            for child in group.get_children():
                child.destroy()
        for key in sorted(devices):
            nearby, disconnected, _, name, path, icon = key
            group = self.nearby if nearby else self.saved
            if not nearby and not group.get_children():
                group.add(label("My devices", "section"))
            action = "Pair" if nearby else ("Connect" if disconnected else "Disconnect")
            if path == self.busy:
                action = "Working…"
            airpods = "airpods" in name.lower()
            glyph = "󱡏" if airpods else ICONS.get(icon, "")
            title = name.removesuffix(" - Find My") if airpods else name
            button = row(glyph, title, action, lambda d=devices[key]: self.activate(d), not disconnected)
            button.set_tooltip_text(name + "\n" + prop(devices[key], "Address", ""))
            button.set_sensitive(on and not self.busy)
            button.device_path = path
            group.add(button)
            if path == focused_path:
                button.show_all()
                button.grab_focus()
        if not self.nearby.get_children():
            self.nearby.add(label("Put a device in pairing mode to find it here." if on
                                  else "Turn on Bluetooth to find devices.", "note"))
        self.body.show_all()
        return True


class Tailscale(Panel):
    def __init__(self):
        super().__init__("Tailscale", "󰖂", None)
        self.add_footer(row("", "Refresh profiles", "", self.refresh))
        self.cli = shutil.which("tailscale")
        self.busy = False
        self.body.add(label("Saved tailnets", "section"))
        self.profiles = stack(6)
        scroll = Gtk.ScrolledWindow()
        scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        scroll.set_max_content_height(318)
        scroll.set_propagate_natural_height(True)
        scroll.add(self.profiles)
        self.body.add(scroll)
        self.refresh()

    def read(self, *args):
        data = subprocess.check_output([self.cli, *args, "--json"], timeout=2,
                                       stderr=subprocess.DEVNULL)
        return json.loads(data)

    def refresh(self):
        if self.busy:
            return
        self.warn()
        for child in self.profiles.get_children():
            child.destroy()
        try:
            profiles = self.read("switch", "--list")
            state = self.read("status", "--peers=false").get("BackendState")
        except (OSError, subprocess.SubprocessError, ValueError):
            self.subtitle.set_text("Unavailable")
            self.warn("Couldn’t read Tailscale profiles. Try refreshing.")
            return
        running = state == "Running"
        self.subtitle.set_text("Connected" if running else "Offline")
        if not profiles:
            self.profiles.add(label("No saved accounts. Sign in with tailscale login.", "note"))
        for profile in sorted(profiles, key=lambda item: not item["selected"]):
            selected = profile["selected"]
            name = profile.get("nickname") or profile.get("account") or profile["tailnet"]
            action = ("✓  Active" if running else "Selected") if selected else "Switch"
            button = row("󰖂", name, action, lambda p=profile: self.switch(p), selected)
            button.set_tooltip_text(profile["tailnet"])
            self.profiles.add(button)
        self.profiles.show_all()

    def switch(self, profile):
        if self.busy or profile["selected"]:
            return
        self.busy = True
        self.body.set_sensitive(False)
        self.subtitle.set_text("Switching…")
        # Only an explicit click on another profile invokes sudo.
        try:
            proc = Gio.Subprocess.new(
                ["sudo", "-n", self.cli, "switch", "--", profile["id"]],
                Gio.SubprocessFlags.STDOUT_SILENCE | Gio.SubprocessFlags.STDERR_SILENCE)
            proc.wait_check_async(None, self.switched)
        except GLib.Error:
            self.failed()

    def switched(self, proc, result):
        try:
            proc.wait_check_finish(result)
        except GLib.Error:
            self.failed()
        else:
            self.window.destroy()

    def failed(self):
        self.busy = False
        self.body.set_sensitive(True)
        self.refresh()
        self.warn("Couldn’t switch tailnets. Check your Tailscale login.")


class AirPods(Panel):
    modes = [("noise", "Noise cancellation", ""), ("transparency", "Transparency", ""),
             ("adaptive", "Adaptive", ""), ("off", "Off", "")]

    def __init__(self):
        super().__init__("AirPods", "󱡏", "airpods-settings")
        self.previous = None
        self.pending = False
        self.refresh()
        GLib.timeout_add(1200, self.refresh)

    def request(self, command, done):
        def finish(proc, result):
            try:
                _, output, _ = proc.communicate_utf8_finish(result)
                done(output if proc.get_successful() else None)
            except GLib.Error:
                done(None)

        flags = Gio.SubprocessFlags.STDOUT_PIPE | Gio.SubprocessFlags.STDERR_SILENCE
        proc = Gio.Subprocess.new(["librepods-ctl", command], flags)
        proc.communicate_utf8_async(None, None, finish)

    def change(self, mode):
        def done(reply):
            self.body.set_sensitive(True)
            self.warn("" if reply else "Couldn’t switch listening mode.")
            self.refresh()

        self.body.set_sensitive(False)
        self.request("noise:" + ("anc" if mode == "noise" else mode), done)

    def refresh(self):
        if not self.pending:
            self.pending = True
            self.request("status", self.render)
        return True

    def render(self, reply):
        self.pending = False
        try:
            snapshot = json.loads(reply or "{}")
        except ValueError:
            snapshot = {}
        # Avoid replacing buttons under the pointer when nothing changed.
        if snapshot == self.previous:
            return
        self.previous = snapshot
        for child in self.body.get_children():
            child.destroy()
        if not snapshot.get("Connected"):
            self.subtitle.set_text("Disconnected")
            return
        mode = snapshot.get("AncMode")
        self.subtitle.set_text("Connected")
        levels = Gtk.Box(spacing=7, homogeneous=True)
        self.body.add(levels)
        for side in ("Left", "Right", "Case"):
            meter = stack(5)
            meter.set_name("meter")
            value = snapshot.get("Battery" + side, -1)
            charging = snapshot.get("Charging" + side)
            meter.add(label(side, "subtitle", 0.5))
            percent = f"{value}%" if 0 <= value <= 100 else "—"
            meter.add(label(percent + (" 󱐋" if charging else ""), "percent", 0.5))
            bar = Gtk.ProgressBar(fraction=max(0, min(value, 100)) / 100)
            if 0 <= value <= 15:
                bar.set_name("low")
            meter.add(bar)
            levels.pack_start(meter, True, True, 0)
        self.body.add(label("Listening mode", "section"))
        for key, title, icon in self.modes:
            selected = mode == key
            self.body.add(row(icon, title, "✓" if selected else "",
                              lambda m=key: self.change(m), selected))
        self.body.show_all()


class Volume(Panel):
    def __init__(self):
        import pulsectl

        super().__init__("Volume", "", "pavucontrol")
        self.audio = pulsectl.Pulse("Waybar volume")
        self.error = pulsectl.PulseError
        self.window.connect("destroy", lambda _: self.audio.close())
        self.current = None
        self.previous = None
        self.dragging = False
        controls = Gtk.Box(spacing=12)
        self.mute = Gtk.Button()
        self.mute.connect("clicked", self.toggle)
        controls.add(self.mute)
        self.slider = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 0, 100, 1)
        self.slider.set_draw_value(False)
        self.slider.get_accessible().set_name("Output volume")
        self.handler = self.slider.connect("value-changed", self.set_volume)
        self.slider.connect("button-press-event", self.drag, True)
        self.slider.connect("button-release-event", self.drag, False)
        controls.pack_start(self.slider, True, True, 0)
        self.percent = label("", "action", 1)
        self.percent.set_width_chars(5)
        controls.add(self.percent)
        self.body.add(controls)
        self.body.add(label("Sound output", "section"))
        self.outputs = stack(6)
        scroll = Gtk.ScrolledWindow()
        scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        scroll.set_max_content_height(220)
        scroll.set_propagate_natural_height(True)
        scroll.add(self.outputs)
        self.body.add(scroll)
        self.refresh()
        GLib.timeout_add(500, self.refresh)

    def drag(self, widget, event, dragging):
        self.dragging = dragging
        return False

    def toggle(self, _):
        if self.current:
            self.apply(self.audio.mute, self.current, not self.current.mute)
            self.refresh()

    def apply(self, action, *args):
        try:
            action(*args)
            self.warn()
        except self.error:
            self.warn("Output unavailable. Choose another device.")

    def set_volume(self, slider):
        value = round(slider.get_value())
        self.percent.set_text(f"{value}%")
        if self.current:
            self.apply(self.audio.volume_set_all_chans, self.current, value / 100)

    def select(self, sink):
        self.apply(self.audio.default_set, sink)
        self.refresh()

    @staticmethod
    def name(sink):
        title = sink.description
        if "airpods" in title.lower():
            return title.removesuffix(" - Find My")
        if sink.proplist.get("device.bus") == "pci" and "Analog Stereo" in title:
            return "Built-in audio"
        return title

    def refresh(self):
        if self.dragging:
            return True
        try:
            sinks = self.audio.sink_list()
            default = self.audio.server_info().default_sink_name
        except self.error:
            self.warn("Audio service unavailable. Reopen this panel to retry.")
            return False
        self.current = sink = next((s for s in sinks if s.name == default), None)
        self.slider.set_sensitive(bool(sink))
        self.mute.set_sensitive(bool(sink))
        self.mute.set_label("󰖁" if not sink or sink.mute else "")
        action = "Unmute" if sink and sink.mute else "Mute"
        self.mute.set_tooltip_text(action)
        self.mute.get_accessible().set_name(action)
        self.subtitle.set_text(("Muted  ·  " if sink and sink.mute else "") +
                               (self.name(sink) if sink else "No output available"))
        level = round(sink.volume.value_flat * 100) if sink else 0
        with self.slider.handler_block(self.handler):
            self.slider.set_value(level)
        self.percent.set_text(f"{level}%")
        snapshot = (default, [(s.index, s.description) for s in sinks])
        if snapshot != self.previous:
            self.previous = snapshot
            for child in self.outputs.get_children():
                child.destroy()
            for output in sinks:
                active = output.name == default
                name = self.name(output)
                icon = "󱡏" if "airpods" in name.lower() else ("" if output.name.startswith("bluez") else "")
                button = row(icon, name, "✓" if active else "", lambda s=output: self.select(s), active)
                button.set_tooltip_text(output.description)
                self.outputs.add(button)
            self.outputs.show_all()
        return True


class Wifi(Panel):
    def __init__(self):
        gi.require_version("NM", "1.0")
        from gi.repository import NM

        super().__init__("Wi-Fi", "", "nm-connection-editor")
        self.nm = NM.Client.new(None)
        self.device = next((d for d in self.nm.get_devices() if isinstance(d, NM.DeviceWifi)), None)
        if not self.device:
            self.subtitle.set_text("No adapter available")
            return
        self.power = Gtk.Switch(valign=Gtk.Align.CENTER)
        self.power.set_active(self.nm.wireless_get_enabled())
        self.power.connect("state-set", self.toggle)
        self.header.add(self.power)
        self.networks = self.device_list()
        self.rows = {}
        self.previous = None
        self.busy = False
        self.refresh()
        self.scan()
        GLib.timeout_add(1000, self.refresh)
        GLib.timeout_add_seconds(20, self.scan)

    def toggle(self, switch, enabled):
        if enabled != self.nm.wireless_get_enabled():
            self.nm.wireless_set_enabled(enabled)
        return False

    def scan(self):
        if self.nm.wireless_get_enabled() and not self.busy:
            self.device.request_scan_async(None, self.scanned)
        return True

    def scanned(self, device, result):
        try:
            device.request_scan_finish(result)
        except GLib.Error:
            # NetworkManager rate-limits scans. Keep its last results visible.
            if not device.get_access_points():
                self.warn("Scan unavailable. Check Wi-Fi settings.")
        else:
            self.warn()

    def connect_network(self, ap, connected):
        self.busy = True
        self.networks.set_sensitive(False)
        self.warn()
        if connected:
            self.nm.deactivate_connection_async(self.device.get_active_connection(), None,
                                                self.completed, self.nm.deactivate_connection_finish)
            return
        # Match the security mode and SSID using NetworkManager's saved profiles.
        # Its existing desktop agent handles credentials for new networks.
        profiles = ap.filter_connections(self.device.get_available_connections())
        if profiles:
            self.nm.activate_connection_async(profiles[0], self.device, ap.get_path(), None,
                                              self.completed, self.nm.activate_connection_finish)
        else:
            self.nm.add_and_activate_connection_async(None, self.device, ap.get_path(), None,
                                                      self.completed, self.nm.add_and_activate_connection_finish)

    def completed(self, client, result, finish):
        try:
            finish(result)
        except GLib.Error:
            self.busy = False
            self.networks.set_sensitive(True)
            self.warn("Couldn’t start that connection. Check Wi-Fi settings.")
        else:
            # Release keyboard focus for the NetworkManager password dialog.
            self.window.destroy()

    def refresh(self):
        from gi.repository import NM

        if self.busy:
            return True
        on = self.nm.wireless_get_enabled()
        self.power.set_active(on)
        self.power.set_sensitive(self.nm.wireless_hardware_get_enabled())
        active = self.device.get_active_access_point()
        networks = {}
        for ap in self.device.get_access_points() if on else []:
            ssid = ap.get_ssid()
            if not ssid:
                continue
            raw = ssid.get_data()
            secure = bool(ap.get_flags() & getattr(NM, "80211ApFlags").PRIVACY)
            key = (raw, secure)
            old = networks.get(key)
            if old is None or ap == active or (old != active and ap.get_strength() > old.get_strength()):
                networks[key] = ap
        self.subtitle.set_text("Off" if not on else "Connected" if active else "Looking for networks…")
        # Signal fluctuations must not move a network out from under the pointer.
        self.available = networks
        snapshot = (on, active, frozenset(networks))
        if snapshot == self.previous:
            for key, button in self.rows.items():
                self.update_signal(button, networks[key], key[1], networks[key] == active)
            return True
        self.previous = snapshot
        self.rows.clear()
        for child in self.networks.get_children():
            child.destroy()
        heading = None
        for (raw, secure), ap in sorted(networks.items(), key=lambda item: (
                item[1] != active, -item[1].get_strength(), item[0])):
            connected = ap == active
            name = NM.utils_ssid_to_utf8(raw)
            section = "Current network" if connected else "Nearby networks"
            if heading != section:
                heading = section
                self.networks.add(label(section, "section"))
            key = (raw, secure)
            button = row("", name, "", lambda k=key, c=connected: self.connect_network(self.available[k], c), connected)
            self.rows[key] = button
            self.update_signal(button, ap, secure, connected)
            self.networks.add(button)
        if heading != "Nearby networks":
            self.networks.add(label("Nearby networks", "section"))
            self.networks.add(label("No other networks found yet." if on else
                                    "Turn on Wi-Fi to find networks.", "note"))
        self.networks.show_all()
        return True


    @staticmethod
    def update_signal(button, ap, secure, connected):
        strength = ap.get_strength()
        button.glyph.set_text(["󰤟", "󰤢", "󰤥", "󰤨"][min(3, strength // 25)])
        action = "Disconnect" if connected else ("  " if secure else "") + f"{strength}%"
        button.action_label.set_text(action)
        security = "Secured" if secure else "Open"
        button.set_tooltip_text(f"{security}  ·  {strength}%")
