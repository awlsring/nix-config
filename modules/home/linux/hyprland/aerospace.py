"""Hyprland actions that need more than one dispatcher."""

import json
import os
import socket
import subprocess
import sys


def query(subject):
    return json.loads(subprocess.check_output(["hyprctl", "-j", subject]))


def dispatch(action, arg=""):
    subprocess.run(["hyprctl", "dispatch", action, arg], check=True)


def selector(name):
    return name if name.isdecimal() else "name:" + name


def cycle(names, step, move):
    current = query("activeworkspace")["name"]
    if current in names:
        destination = names[(names.index(current) + step) % len(names)]
    else:
        destination = names[0 if step > 0 else -1]
    dispatch("movetoworkspace" if move else "workspace", selector(destination))


def place(names):
    outputs = [m["name"] for m in query("monitors")]
    if len(outputs) < 2:
        return  # Hyprland already migrates workspaces off a disconnected output.
    panel = next((m for m in outputs if m.startswith("eDP-")), outputs[1])
    main = next(m for m in outputs if m != panel)
    for ws in query("workspaces"):
        name = ws["name"]
        target = main if name.isdecimal() else panel
        if name in names and ws["monitor"] != target:
            dispatch("moveworkspacetomonitor", f"{selector(name)} {target}")


def watch(names):
    runtime = os.environ["XDG_RUNTIME_DIR"]
    instance = os.environ["HYPRLAND_INSTANCE_SIGNATURE"]
    with socket.socket(socket.AF_UNIX) as events:
        events.connect(f"{runtime}/hypr/{instance}/.socket2.sock")
        place(names)
        for line in events.makefile():
            if line.partition(">>")[0] in {"monitoradded", "monitorremoved", "configreloaded"}:
                place(names)


def join(active, direction):
    # A group must exist on the destination before moveintogroup can use it.
    dispatch("movefocus", direction)
    neighbor = query("activewindow")
    if neighbor and neighbor["address"] == active["address"]:
        return
    if neighbor and neighbor["workspace"] == active["workspace"] and not neighbor["grouped"]:
        dispatch("togglegroup")
    dispatch("focuswindow", "address:" + active["address"])
    if neighbor and neighbor["workspace"] == active["workspace"]:
        dispatch("moveintogroup", direction)


def workspace_action(active, action):
    clients = query("clients")
    visited = set()
    for client in clients:
        if client["workspace"] != active["workspace"] or not client["mapped"]:
            continue
        address = client["address"]
        if action == "close-others":
            if address != active["address"]:
                dispatch("closewindow", "address:" + address)
        elif client["grouped"] and address not in visited:
            visited.update(client["grouped"])
            dispatch("focuswindow", "address:" + address)
            dispatch("togglegroup")
    if action == "flatten":
        dispatch("focuswindow", "address:" + active["address"])


def main(names, action, *args):
    if action == "monitors":
        return watch(names)
    if action in ("cycle", "move"):
        return cycle(names, int(args[0]), action == "move")
    active = query("activewindow")
    if not active:
        return
    if action == "resize":
        monitor = next(m for m in query("monitors") if m["id"] == active["monitor"])
        # A full-width tile can only share a split with a tile above or below.
        width = monitor["width"] / monitor["scale"] - sum(monitor["reserved"][::2])
        vertical = not active["floating"] and active["size"][0] >= width - 24
        dispatch("resizeactive", f"0 {args[0]}" if vertical else f"{args[0]} 0")
    elif action == "join":
        join(active, args[0])
    elif action in ("flatten", "close-others"):
        workspace_action(active, action)


if __name__ == "__main__":
    main(json.loads(sys.argv[1]), *sys.argv[2:])
