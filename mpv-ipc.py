#!/usr/bin/env python3

import json
import math
import os
import socket
import sys
from pathlib import Path


def send_commands(connection, commands):
    pending = {}
    for request_id, command in enumerate(commands, 1):
        payload = json.dumps({"command": command, "request_id": request_id})
        connection.sendall((payload + "\n").encode("utf-8"))
        pending[request_id] = None

    buffered = b""
    while any(response is None for response in pending.values()):
        chunk = connection.recv(4096)
        if not chunk:
            raise OSError("mpv closed its IPC connection")
        buffered += chunk
        while b"\n" in buffered:
            line, buffered = buffered.split(b"\n", 1)
            try:
                response = json.loads(line.decode("utf-8"))
            except (UnicodeDecodeError, json.JSONDecodeError):
                continue
            request_id = response.get("request_id")
            if request_id in pending:
                pending[request_id] = response
    return pending


def main(argv):
    if len(argv) < 3:
        return 2
    socket_path, action = argv[1], argv[2]
    if action == "status":
        properties = ["media-title", "time-pos", "duration", "pause", "loop-file"]
        commands = [["get_property", name] for name in properties]
    elif action == "toggle":
        commands = [["cycle", "pause"]]
    elif action == "play":
        commands = [["set_property", "pause", False]]
    elif action == "previous":
        commands = [["playlist-prev"]]
    elif action == "next":
        commands = [["playlist-next"]]
    elif action == "seek" and len(argv) == 4:
        position = float(argv[3])
        if not math.isfinite(position) or position < 0:
            return 2
        commands = [["set_property", "time-pos", position]]
    elif action == "repeat" and len(argv) == 4 and argv[3] in ("no", "inf"):
        commands = [["set_property", "loop-file", argv[3]]]
    elif action == "thumbnail":
        cache_home = os.environ.get("XDG_CACHE_HOME")
        cache_dir = Path(cache_home) if cache_home else Path.home() / ".cache"
        thumbnail_path = cache_dir / "oma-island" / "mpv-thumbnail.png"
        thumbnail_path.parent.mkdir(parents=True, exist_ok=True)
        commands = [["screenshot-to-file", str(thumbnail_path), "video"]]
    else:
        return 2

    try:
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as connection:
            connection.settimeout(5.0 if action == "thumbnail" else 0.75)
            connection.connect(socket_path)
            responses = send_commands(connection, commands)
    except (OSError, ValueError, TimeoutError) as error:
        print(str(error), file=sys.stderr)
        return 1

    if action != "status":
        for response in responses.values():
            if response.get("error") != "success":
                print("mpv IPC command failed: " + str(response.get("error", "unknown error")), file=sys.stderr)
                return 1

    if action == "status":
        values = [responses[request_id].get("data") for request_id in range(1, 6)]
        print(json.dumps({
            "title": values[0] or "",
            "position": values[1],
            "duration": values[2],
            "paused": values[3] is True,
            "loopFile": values[4],
        }))
    elif action == "thumbnail":
        print(json.dumps({"url": thumbnail_path.as_uri()}))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
