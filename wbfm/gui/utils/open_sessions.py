"""
Which computers have a project open in the Trace Explorer right now.

The Windows PC and a Mac open the same projects on the scratch share, and manual annotations are saved to the same
files there: whichever saves last wins. Each Trace Explorer session leaves a small marker file in
<project>/log/open_sessions/ while it runs, so a second computer can warn before opening the same recording.
Standard library only (psutil is used when available to drop markers of crashed sessions on this computer).
"""
import atexit
import datetime
import getpass
import json
import os
import socket
import threading
from pathlib import Path
from typing import Dict, List

SESSIONS_SUBDIR = os.path.join("log", "open_sessions")
HEARTBEAT_MINUTES = 5  # an open session rewrites its marker this often
STALE_AFTER_MINUTES = 20  # a marker not refreshed for this long is a leftover (force quit, crash), not an open session


def _project_dir(project_path: str) -> Path:
    p = Path(project_path)
    return p.parent if p.suffix in (".yaml", ".yml") else p


def _this_host() -> str:
    return socket.gethostname().split(".")[0]


def _pid_alive(pid: int) -> bool:
    try:
        import psutil
    except ImportError:
        return False  # cannot tell; on this computer a second window is not the risk this guards against
    return psutil.pid_exists(pid)


def other_open_sessions(project_path: str, now: datetime.datetime = None) -> List[Dict]:
    """Live sessions of this project other than this process (removes markers of sessions that are gone)"""
    folder = _project_dir(project_path) / SESSIONS_SUBDIR
    now = now or datetime.datetime.now()
    sessions = []
    try:
        markers = sorted(folder.glob("*.json"))
    except OSError:
        return []
    for m in markers:
        try:
            info = json.loads(m.read_text(encoding="utf-8"))
            last_seen = datetime.datetime.fromisoformat(info.get("heartbeat", info["opened"]))
        except (OSError, ValueError, KeyError):
            continue
        same_host = info.get("host") == _this_host()
        if same_host and info.get("pid") == os.getpid():
            continue
        gone = (same_host and not _pid_alive(int(info.get("pid", -1)))) or \
            (now - last_seen).total_seconds() > STALE_AFTER_MINUTES * 60
        if gone:
            try:
                m.unlink()
            except OSError:
                pass
            continue
        sessions.append(info)
    return sessions


def register_open_session(project_path: str) -> None:
    """Leave a marker while this process has the project open, refreshed every HEARTBEAT_MINUTES by a daemon thread
    and removed at exit (after a force quit it simply goes stale). Never raises."""
    info = {"host": _this_host(), "user": getpass.getuser(), "pid": os.getpid(),
            "opened": datetime.datetime.now().isoformat(timespec="seconds")}
    try:
        folder = _project_dir(project_path) / SESSIONS_SUBDIR
        folder.mkdir(parents=True, exist_ok=True)
        marker = folder / f"{_this_host()}_{os.getpid()}.json"
    except Exception:
        return
    stop = threading.Event()

    def _write():
        try:
            marker.write_text(json.dumps(dict(info, heartbeat=datetime.datetime.now().isoformat(timespec="seconds"))),
                              encoding="utf-8")
        except Exception:
            pass

    def _heartbeat():
        while not stop.wait(HEARTBEAT_MINUTES * 60):
            _write()

    _write()
    threading.Thread(target=_heartbeat, name="open-session-heartbeat", daemon=True).start()

    def _remove():
        stop.set()
        try:
            marker.unlink()
        except OSError:
            pass
    atexit.register(_remove)


def describe_sessions(sessions: List[Dict]) -> str:
    lines = []
    for s in sessions:
        try:
            since = datetime.datetime.fromisoformat(s["opened"]).strftime("%a %H:%M")
        except (KeyError, ValueError):
            since = "?"
        lines.append(f"{s.get('host', '?')} ({s.get('user', '?')}), since {since}")
    return "\n".join(lines)
