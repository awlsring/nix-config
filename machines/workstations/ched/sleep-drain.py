"""Record battery use across the entire sleep session, including hibernation."""
import json
from pathlib import Path
import sys
import time

STATE = Path("/run/sleep-drain/start.json")
POWER = Path("/sys/class/power_supply")
STATS = Path("/sys/power/suspend_stats")


def read(path):
    try:
        return int(path.read_text())
    except (OSError, ValueError):
        return None


def sample():
    battery = POWER / "BAT1"
    return dict(time=time.clock_gettime(time.CLOCK_BOOTTIME),
                charge=read(battery / "charge_now"), full=read(battery / "charge_full"),
                ac=read(POWER / "ACAD/online"), hw=read(STATS / "total_hw_sleep"),
                suspends=read(STATS / "success"))


def percent(point):
    if point["charge"] is None or not point["full"]:
        return "unknown"
    return f'{100 * point["charge"] / point["full"]:.1f}%'


def report(start, end):
    elapsed = end["time"] - start["time"]
    if elapsed <= 0:
        return "No elapsed sleep time"
    fields = [f"{elapsed / 60:.1f} min", f"{percent(start)} → {percent(end)}"]
    if start["ac"] == end["ac"] == 0:
        if start["full"] and None not in (start["charge"], end["charge"]):
            loss = 100 * (start["charge"] - end["charge"]) / start["full"]
            fields.append(f"{loss:.2f} percentage points lost")
            if elapsed >= 300:
                fields.append(f"{loss * 3600 / elapsed:.2f} points/h")
    else:
        fields.append("AC present, changed or unknown")
    if None not in (start["hw"], end["hw"], start["suspends"], end["suspends"]):
        # Kernel suspend residency is in microseconds and excludes time powered off.
        hw = end["hw"] - start["hw"]
        if hw >= 0 and end["suspends"] > start["suspends"]:
            fields.append(f"{hw / 60_000_000:.1f} min hardware sleep")
    return " | ".join(fields)


if __name__ == "__main__":
    now = sample()
    if sys.argv[1] == "start":
        STATE.write_text(json.dumps(now))
        print(f"Entering sleep at {percent(now)}")
    elif STATE.exists():
        print(report(json.loads(STATE.read_text()), now))
