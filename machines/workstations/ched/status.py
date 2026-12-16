"""Waybar status producers. Never read camera, microphone or screen contents."""
import html
import json
import os
from pathlib import Path
import subprocess
import sys
import time
from xml.etree import ElementTree
from urllib.parse import urlencode

CONFIG = Path(os.getenv("XDG_CONFIG_HOME", Path.home() / ".config")) / "waybar/weather.json"
CACHE = Path(os.getenv("XDG_CACHE_HOME", Path.home() / ".cache")) / "waybar-forecast.json"
AWAKE = "waybar-keep-awake.service"


def command(*args):
    return subprocess.run(args, capture_output=True, text=True, timeout=4).stdout.strip()


def emit(text, tooltip="", style=""):
    print(json.dumps({"text": text, "tooltip": html.escape(tooltip), "class": style}), flush=True)


def fetch(url, params):
    return json.loads(subprocess.check_output(
        ["curl", "-fsS", "--max-time", "9", url + "?" + urlencode(params)],
        stderr=subprocess.DEVNULL))


def condition(code, day=True):
    if code == 0:
        return ("", "Clear") if day else ("", "Clear")
    if code <= 3:
        return ("", "Cloudy") if code == 3 else ("󰖕", "Partly cloudy")
    if code <= 48:
        return "󰖑", "Fog"
    if code <= 57:
        return "󰖗", "Drizzle"
    if 71 <= code <= 77 or code in (85, 86):
        return "", "Snow"
    if code >= 95:
        return "", "Thunderstorms"
    return "󰖖", "Rain"


def read_json(path):
    try:
        return json.loads(path.read_text())
    except (OSError, ValueError):
        return {}


def write_json(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    temp = path.with_suffix(f".{os.getpid()}.tmp")
    temp.write_text(json.dumps(data))
    temp.chmod(0o600)
    temp.replace(path)


SEATTLE = {"name": "Seattle, WA", "latitude": 47.61, "longitude": -122.33, "unit": "F"}


def locate():
    # Use the exit IP only. Never send the list of nearby Wi-Fi networks.
    try:
        xml = subprocess.check_output(["curl", "-fsS", "--max-time", "4",
                                       "https://geoip.ubuntu.com/lookup"], stderr=subprocess.DEVNULL)
        city = ElementTree.fromstring(xml)
        if city.findtext("Status") == "OK" and city.findtext("City"):
            name = ", ".join(filter(None, (city.findtext("City"), city.findtext("RegionCode"))))
            return {"name": name, "latitude": round(float(city.findtext("Latitude", "")), 2),
                    "longitude": round(float(city.findtext("Longitude", "")), 2), "unit": "F"}
    except (OSError, ValueError, ElementTree.ParseError, subprocess.SubprocessError):
        pass
    return dict(SEATTLE, fallback=True)


def weather():
    config = read_json(CONFIG)
    report = read_json(CACHE)
    if report.get("config") != config:
        report = {}
    if time.time() - report.get("saved", 0) >= 900:
        location = config if config.get("name") else locate()
        try:
            data = fetch("https://api.open-meteo.com/v1/forecast", {
                "latitude": location["latitude"], "longitude": location["longitude"],
                "timezone": "auto", "forecast_days": 2,
                "temperature_unit": "fahrenheit" if location["unit"] == "F" else "celsius",
                "current": "temperature_2m,weather_code,is_day",
                "hourly": "temperature_2m,weather_code,is_day,precipitation_probability"})
            if data.get("current") and data.get("hourly"):
                report = dict(data, saved=time.time(), location=location, config=config)
                write_json(CACHE, report)
        except (OSError, ValueError, KeyError, subprocess.SubprocessError):
            pass
    now = report.get("current")
    if now and time.time() - report["saved"] < 7200:
        icon, _ = condition(now["weather_code"], now["is_day"])
        emit(f"{icon}  {now['temperature_2m']:.0f}°", style="stale" if time.time()-report["saved"]>1200 else "")
    else:
        emit("", style="stale")


def playing():
    # Metadata is used only in the popup. Keep long track names off the bar.
    for line in command("playerctl", "-a", "status", "-f", "{{playerInstance}} {{status}}").splitlines():
        player, _, state = line.rpartition(" ")
        if state == "Playing":
            return player
    return ""


def capture(nodes):
    active = set()
    for node in nodes.values():
        props = node.get("props", {})
        if node.get("state") != "running":
            continue
        kind = props.get("media.class", "")
        role = props.get("media.role", "")
        name = props.get("node.name", "").lower()
        if kind == "Audio/Source" and not name.endswith(".monitor"):
            active.add("Microphone")
        if kind == "Video/Source":
            if role == "Camera" or props.get("device.api") in ("v4l2", "libcamera"):
                active.add("Camera")
            elif role in ("Screen", "ScreenCast") or "portal" in name or "screencast" in name or name.startswith("xdp"):
                active.add("Screen sharing")
    return active


def cameras(update):
    # Apps can open a V4L2 device directly without creating a PipeWire node.
    # Watch open/close events; no video frames are requested.
    from inotify_simple import INotify, flags
    with INotify() as watch:
        watch.add_watch("/dev", flags.CREATE | flags.DELETE)
        while True:
            devices = list(Path("/dev").glob("video[0-9]*"))
            for path in devices:
                try:
                    watch.add_watch(path, flags.OPEN | flags.CLOSE_WRITE | flags.CLOSE_NOWRITE)
                except OSError:
                    continue
            active = bool(devices and command("fuser", *map(str, devices)))
            update("v4l2", {"Camera"} if active else set())
            while not any(not e.name or e.name.startswith("video") for e in watch.read()):
                pass


def privacy():
    import threading
    icons = {"Microphone": ("", "#f9b780"), "Camera": ("", "#99dece"),
             "Screen sharing": ("󰍹", "#f49bb0")}
    nodes = {}
    previous = None
    sources = {}
    lock = threading.Lock()

    def update(source, active):
        nonlocal previous
        with lock:
            sources[source] = active
            current = set().union(*sources.values())
            if current != previous:
                text = "  ".join(f'<span foreground="{color}">{icon}</span>'
                                  for kind, (icon, color) in icons.items() if kind in current)
                emit(text, "In use · " + ", ".join(sorted(current)))
                previous = current

    threading.Thread(target=cameras, args=(update,), daemon=True).start()
    # pw-dump sends an initial snapshot followed by partial updates and removals.
    with subprocess.Popen(["pw-dump", "-m", "-N"], stdout=subprocess.PIPE, text=True) as proc:
        lines = []
        for line in proc.stdout:
            lines.append(line)
            if line.rstrip() != "]":
                continue
            for obj in json.loads("".join(lines)):
                key = obj["id"]
                if obj.get("info") is None:
                    nodes.pop(key, None)
                elif obj.get("type") == "PipeWire:Interface:Node" or key in nodes:
                    info = obj["info"]
                    nodes.setdefault(key, {}).update({k: info[k] for k in ("state", "props") if k in info})
            lines.clear()
            update("pipewire", capture(nodes))


if __name__ == "__main__":
    mode = sys.argv[1]
    if mode == "weather":
        weather()
    elif mode == "privacy":
        privacy()
    elif mode == "playing":
        emit("" if playing() else "")
    elif mode == "control":
        awake = command("systemctl", "--user", "is-active", AWAKE) == "active"
        emit("  " if awake else "", style="awake" if awake else "")
