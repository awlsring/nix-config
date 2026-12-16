"""Desktop menus and the shared Waybar panel entry point."""
import calendar
from datetime import date, datetime, timedelta
from pathlib import Path
import os
import subprocess
import sys
import threading
import time
from urllib.parse import unquote, urlparse

from panel import (AirPods, Battery, Bluetooth, Tailscale, Volume, Wifi,
                   Panel, Gdk, GLib, Gtk, Pango, label, row, stack)
from gi.repository import GdkPixbuf
from status import (AWAKE, CACHE, CONFIG, command, condition, fetch, playing,
                    read_json, write_json)


def button(text, action, name="compact"):
    widget = Gtk.Button(label=text, name=name)
    widget.connect("clicked", lambda _: action())
    return widget


def short(text, name=""):
    widget = label(text, name)
    widget.set_max_width_chars(1)
    widget.set_ellipsize(Pango.EllipsizeMode.END)
    return widget


def pair(left, right):
    line = Gtk.Box(spacing=10)
    line.pack_start(left, True, True, 0)
    line.add(right)
    return line


def clear(box):
    for child in box.get_children():
        child.destroy()


def background(work, done):
    def run():
        try:
            result = work()
        except (OSError, ValueError, KeyError, subprocess.SubprocessError, GLib.Error):
            result = None
        GLib.idle_add(done, result)
    threading.Thread(target=run, daemon=True).start()


def upcoming():
    import recurring_ical_events
    from icalendar import Calendar

    now = datetime.now().astimezone()
    root = Path(os.getenv("XDG_DATA_HOME", Path.home() / ".local/share")) / "evolution/calendar"
    events = []
    for path in root.glob("*/*.ics"):
        try:
            data = Calendar.from_ical(path.read_bytes())
            for item in recurring_ical_events.of(data).between(now.date(), now.date() + timedelta(days=31)):
                start = item.decoded("DTSTART")
                if isinstance(start, datetime):
                    start = start.astimezone()
                    if start < now:
                        continue
                    when = start.strftime("%H:%M")
                else:
                    start = datetime.combine(start, datetime.min.time()).astimezone()
                    when = "All day"
                events.append((start, when, str(item.get("SUMMARY", "Busy"))))
        except (OSError, ValueError, KeyError, TypeError):
            continue
    return sorted(events)[:3]


class CalendarPanel(Panel):
    def __init__(self):
        super().__init__("Calendar", "", "gnome-calendar")
        self.today = date.today()
        self.subtitle.set_text(self.today.strftime("%A, %B %-d"))
        self.header.add(button("Today", lambda: self.month(0)))
        self.heading = label("", "heading")
        arrows = Gtk.Box(spacing=6)
        for step, glyph in ((-1, ""), (1, "")):
            arrows.add(button(glyph, lambda s=step: self.month(s)))
        self.body.add(pair(self.heading, arrows))
        self.grid = Gtk.Grid(column_homogeneous=True, row_spacing=3)
        self.body.add(self.grid)
        self.month(0)
        self.body.add(label("Next 30 days", "section"))
        self.events = stack(5)
        self.events.add(label("Checking calendar…", "note"))
        self.body.add(self.events)
        background(upcoming, self.show_events)

    def month(self, step):
        if not step:
            self.page = self.today.replace(day=1)
        else:
            self.page = (self.page + timedelta(days=32 if step > 0 else -1)).replace(day=1)
        clear(self.grid)
        self.heading.set_text(self.page.strftime("%B %Y"))
        for col, day in enumerate("SMTWTFS"):
            self.grid.attach(label(day, "section", 0.5), col, 0, 1, 1)
        start = self.page - timedelta(days=(self.page.weekday() + 1) % 7)
        for i in range(42):
            day = start + timedelta(days=i)
            style = "today" if day == self.today else "date" if day.month == self.page.month else "other"
            self.grid.attach(label(str(day.day), style, 0.5), i % 7, i // 7 + 1, 1, 1)
        self.grid.show_all()

    def show_events(self, events):
        clear(self.events)
        for dt, when, title in events or []:
            self.events.add(pair(short(title), label(dt.strftime("%b %-d  ") + when, "subtitle")))
        if not events:
            self.events.add(label("No upcoming local events" if events == [] else "Calendar unavailable", "note"))
        self.events.show_all()


class Weather(Panel):
    def __init__(self):
        super().__init__("Weather", "", None)
        self.location = {}
        self.add_footer(row("", "Change city", "", self.edit))
        self.show_forecast()

    def show_forecast(self):
        clear(self.body)
        data = read_json(CACHE)
        self.location = data.get("location", {})
        source = "Fallback" if self.location.get("fallback") else "Automatic" if not data.get("config") else "Pinned"
        self.subtitle.set_text(self.location.get("name", "Seattle, WA") + "  ·  " + source)
        if not self.location or time.time() - data["saved"] > 7200:
            self.body.add(label("Forecast unavailable", "note"))
            self.body.add(button("Retry", self.reload))
        else:
            now = data["current"]
            icon, description = condition(now["weather_code"], now["is_day"])
            self.body.add(pair(label(f"{icon}   {description}", "heading"),
                               label(f"{now['temperature_2m']:.0f}°{self.location['unit']}", "charge")))
            self.body.add(pair(label("Next six hours", "section"), label("Precipitation", "section")))
            hourly = data["hourly"]
            indices = [i for i, hour in enumerate(hourly["time"]) if hour > now["time"]][:6]
            for i in indices:
                icon, description = condition(hourly["weather_code"][i], hourly["is_day"][i])
                text = f"{hourly['time'][i][-5:]}     {icon}     {hourly['temperature_2m'][i]:.0f}°"
                self.body.add(pair(label(text), label(f"{hourly['precipitation_probability'][i]}%", "action")))
            self.body.add(label("Open-Meteo  ·  Updated " + now["time"][-5:] + " local time", "note"))
        self.body.show_all()

    def edit(self):
        clear(self.body)
        self.subtitle.set_text("Location")
        entry = Gtk.Entry(placeholder_text="City or postal code")
        self.body.add(entry)
        def automatic():
            write_json(CONFIG, {})
            self.reload()
        self.body.add(button("Use automatic location  ·  °F", automatic))
        results = stack(4)
        def choose(place):
            self.location = dict(place, unit="F")
            write_json(CONFIG, self.location)
            self.reload()
        def display(places):
            self.busy = False
            clear(results)
            if not places:
                results.add(label("No results. Try a different city.", "note"))
            for place in places or []:
                results.add(row("", place["name"], "", lambda p=place: choose(p)))
            results.show_all()
        def search(*_):
            city = entry.get_text().strip()
            if not city or self.busy:
                return
            self.busy = True
            def lookup():
                data = fetch("https://geocoding-api.open-meteo.com/v1/search", {"name": city, "count": 4})
                return [dict(name=", ".join(filter(None, [p["name"], p.get("admin1"), p.get("country_code")])),
                             latitude=p["latitude"], longitude=p["longitude"]) for p in data.get("results", [])]
            background(lookup, display)
        self.busy = False
        entry.connect("activate", search)
        self.body.add(button("Find city", search))
        self.body.add(results)
        self.body.add(label("City search and forecast by Open-Meteo", "note"))
        self.body.show_all()

    def reload(self):
        clear(self.body)
        self.body.add(label("Updating forecast…", "note"))
        self.body.show_all()
        def update():
            subprocess.run([sys.executable, str(Path(__file__).with_name("status.py")), "weather"],
                           stdout=subprocess.DEVNULL, timeout=12)
            subprocess.run(["systemctl", "--user", "kill", "--kill-whom=main", "--signal=RTMIN+9", "waybar.service"], check=False)
        background(update, lambda _: self.show_forecast())


class Monitor(Panel):
    def __init__(self):
        import psutil
        self.ps = psutil
        super().__init__("System monitor", "", "missioncenter")
        self.meters = []
        for title in ("CPU", "Memory", "Disk"):
            value = label("", "action")
            gauge = Gtk.ProgressBar(name="usage")
            self.meters.append((value, gauge))
            self.body.add(pair(label(title), value))
            self.body.add(gauge)
        self.body.add(pair(label("Top processes", "section"), label("CPU", "section")))
        self.tasks = stack(6)
        self.tasks.add(label("Sampling processes…", "note"))
        self.body.add(self.tasks)
        self.initial = True
        self.refresh()
        GLib.timeout_add(1600, self.refresh)

    def refresh(self):
        ps = self.ps
        temp = ps.sensors_temperatures().get("k10temp", [])
        self.subtitle.set_text(f"{ps.cpu_count()} threads" + (f"   ·   {temp[0].current:.0f}°C" if temp else ""))
        mem, disk = ps.virtual_memory(), ps.disk_usage("/")
        for (text, gauge), (pct, size) in zip(self.meters, [
                (ps.cpu_percent(), ""), (mem.percent, f"{(mem.total-mem.available)/2**30:.1f} GiB"),
                (disk.percent, f"{disk.used/2**30:.0f} GiB")]):
            text.set_text((size + "   ·   " if size else "") + f"{pct:.0f}%")
            gauge.set_fraction(pct / 100)
        tasks = []
        for process in ps.process_iter(["name", "cpu_percent"]):
            tasks.append((process.info["cpu_percent"] or 0, process.info["name"] or "Unknown"))
        if not self.initial:
            clear(self.tasks)
            for cpu, name in sorted(tasks, reverse=True)[:5]:
                self.tasks.add(pair(short(name), label(f"{cpu:.1f}%", "subtitle")))
            self.tasks.show_all()
        self.initial = False
        return True


class NowPlaying(Panel):
    def __init__(self):
        super().__init__("Now playing", "", None)
        self.player = playing()
        self.cover = Gtk.Stack()
        self.cover.set_size_request(88, 88)
        self.cover.add_named(label("", "album", 0.5), "placeholder")
        self.art = Gtk.Image()
        self.cover.add_named(self.art, "art")
        self.song, self.artist = short("", "heading"), short("", "subtitle")
        info = stack(4)
        info.set_valign(Gtk.Align.CENTER)
        info.add(self.song)
        info.add(self.artist)
        line = Gtk.Box(spacing=14)
        line.add(self.cover)
        line.pack_start(info, True, True, 0)
        self.body.add(line)
        self.progress = Gtk.ProgressBar(name="usage")
        self.body.add(self.progress)
        self.elapsed, self.length = label("", "subtitle"), label("", "subtitle")
        self.body.add(pair(self.elapsed, self.length))
        controls = Gtk.Box(spacing=8, homogeneous=True)
        for icon, action in [("", "previous"), ("", "play-pause"), ("", "next")]:
            b = button(icon, lambda a=action: self.control(a))
            b.set_tooltip_text(action.replace("-", " ").title())
            if action == "play-pause":
                self.toggle = b
            controls.add(b)
        self.body.add(controls)
        self.url = None
        self.refresh()
        GLib.timeout_add(1000, self.refresh)

    def control(self, action):
        if self.player:
            subprocess.Popen(["playerctl", "-p", self.player, action])

    def artwork(self, url):
        self.url = url
        self.cover.set_visible_child_name("placeholder")
        def load():
            parsed = urlparse(url)
            if parsed.scheme == "file" and not parsed.netloc:
                return GdkPixbuf.Pixbuf.new_from_file_at_scale(unquote(parsed.path), 88, 88, True)
            if parsed.scheme == "https":
                data = subprocess.check_output(["curl", "-fsS", "--max-time", "5",
                                                "--max-filesize", "5000000", "--", url],
                                                stderr=subprocess.DEVNULL)
                loader = GdkPixbuf.PixbufLoader()
                loader.set_size(88, 88)
                loader.write(data)
                loader.close()
                return loader.get_pixbuf()
        def done(image):
            if image and self.url == url:
                self.art.set_from_pixbuf(image)
                self.cover.set_visible_child_name("art")
        if url:
            background(load, done)

    def refresh(self):
        if not self.player:
            self.subtitle.set_text("No active player")
            return False
        fields = ["status", "title", "artist", "position", "mpris:length", "mpris:artUrl"]
        fmt = "|:|".join("{{" + field + "}}" for field in fields)
        values = command("playerctl", "-p", self.player, "metadata", "-f", fmt).split("|:|")
        if len(values) != 6:
            self.subtitle.set_text("No track information")
            return True
        state, title, artist, pos, length, url = values
        self.subtitle.set_text(self.player.split(".")[0].title())
        self.song.set_text(title or "Untitled")
        self.artist.set_text(artist)
        self.toggle.set_label("" if state == "Playing" else "")
        if url != self.url:
            self.artwork(url)
        def seconds(value):
            return int(value) // 1000000 if value.isdigit() else 0
        def clock(value):
            return f"{value//60}:{value%60:02d}"
        elapsed, total = seconds(pos), seconds(length)
        self.progress.set_fraction(min(1, elapsed / total) if total else 0)
        self.elapsed.set_text(clock(elapsed))
        self.length.set_text(clock(total) if total else "Live")
        return True


class Control(Panel):
    def __init__(self):
        super().__init__("Control Center", "", None)
        self.subtitle.set_text("Display and power")
        self.dragging = False
        for title, device in (("Screen", "amdgpu_bl1"), ("Keyboard", "framework_laptop::kbd_backlight")):
            self.brightness(title, device)
        self.body.add(row("󰍹", "Displays", "", lambda: self.launch("nwg-displays")))
        self.body.add(row("", "Share files", "", lambda: self.launch("localsend_app")))
        self.body.add(label("Keep awake", "section"))
        self.timers = Gtk.Box(homogeneous=True, spacing=6)
        self.body.add(self.timers)
        self.choices = {}
        for name, duration in [("Off", ""), ("30m", "30m"), ("1h", "1h"), ("2h", "2h"), ("∞", "infinity")]:
            b = button(name, lambda d=duration: self.awake(d))
            if duration == "infinity":
                b.set_tooltip_text("Until turned off or signed out")
            self.timers.add(b)
            self.choices[duration] = b
        self.body.add(label("Automatic screen locking stays on.", "note"))
        self.add_footer(row("", "Lock, sleep or shut down", "", lambda: self.launch("wlogout")))
        self.refresh()
        GLib.timeout_add_seconds(5, self.refresh)

    def brightness(self, title, device):
        args = ["brightnessctl", "-d", device]
        maximum = command(*args, "max")
        if not maximum.isdigit() or not int(maximum):
            return
        current = round(int(command(*args, "get")) * 100 / int(maximum))
        percent = label(f"{current}%", "action")
        self.body.add(pair(label(title), percent))
        slider = Gtk.Scale.new_with_range(Gtk.Orientation.HORIZONTAL, 1 if title == "Screen" else 0, 100, 1)
        slider.get_accessible().set_name(title + " brightness")
        slider.set_value(current)
        slider.set_draw_value(False)
        def changed(scale):
            value = f"{scale.get_value():.0f}%"
            percent.set_text(value)
            subprocess.run([*args, "-q", "set", value], check=False)
        slider.connect("value-changed", changed)
        slider.connect("button-press-event", lambda *_: setattr(self, "dragging", True))
        slider.connect("button-release-event", lambda *_: setattr(self, "dragging", False))
        self.body.add(slider)

    def awake(self, duration):
        args = ["systemctl", "--user"]
        subprocess.run([*args, "stop", AWAKE], stderr=subprocess.DEVNULL)
        if duration:
            result = subprocess.run(["systemd-run", "--user", "--quiet", "--collect",
                                     "--unit=" + AWAKE, "--property=PartOf=graphical-session.target",
                                     "sleep", duration])
            self.warn("Unable to start Keep Awake." if result.returncode else "")
        self.refresh()
        subprocess.run(["systemctl", "--user", "kill", "--kill-whom=main", "--signal=RTMIN+10", "waybar.service"])

    def refresh(self):
        value = ""
        if command("systemctl", "--user", "is-active", AWAKE) == "active":
            line = command("systemctl", "--user", "show", AWAKE, "-p", "ExecStart", "--value")
            value = next((key for key in self.choices if key and "sleep " + key in line), "infinity")
        for key, choice in self.choices.items():
            choice.set_name("active" if key == value else "compact")
        return True


if __name__ == "__main__":
    panels = {"airpods": AirPods, "bluetooth": Bluetooth, "volume": Volume,
              "wifi": Wifi, "tailscale": Tailscale, "battery": Battery,
              "calendar": CalendarPanel, "weather": Weather, "monitor": Monitor,
              "playing": NowPlaying, "control": Control}
    panel = panels[sys.argv[2]]()
    panel.window.show_all()
    panel.window.set_focus(None)
    Gtk.main()
