"""Markers that let one computer see that a project is already open in the Trace Explorer on another"""
import datetime
import json
import os

from wbfm.gui.utils import open_sessions as osess


def write_marker(project, host, pid, opened):
    folder = project / osess.SESSIONS_SUBDIR
    folder.mkdir(parents=True, exist_ok=True)
    m = folder / f"{host}_{pid}.json"
    m.write_text(json.dumps({"host": host, "user": "someone", "pid": pid, "opened": opened.isoformat()}))
    return m


def test_session_on_another_computer_is_reported(tmp_path):
    write_marker(tmp_path, "zimmer-win-pc", 1234, datetime.datetime.now())
    found = osess.other_open_sessions(str(tmp_path / "project_config.yaml"))
    assert [s["host"] for s in found] == ["zimmer-win-pc"]
    assert "zimmer-win-pc (someone), since" in osess.describe_sessions(found)


def test_markers_without_recent_heartbeat_are_leftovers_and_removed(tmp_path):
    m = write_marker(tmp_path, "zimmer-win-pc", 1234, datetime.datetime.now() - datetime.timedelta(minutes=30))
    assert osess.other_open_sessions(str(tmp_path)) == []
    assert not m.exists()


def test_dead_session_on_this_computer_is_removed(tmp_path, monkeypatch):
    monkeypatch.setattr(osess, "_pid_alive", lambda pid: False)
    m = write_marker(tmp_path, osess._this_host(), 99999, datetime.datetime.now())
    assert osess.other_open_sessions(str(tmp_path)) == []
    assert not m.exists()


def test_own_marker_is_not_a_conflict_and_is_written(tmp_path):
    osess.register_open_session(str(tmp_path / "project_config.yaml"))
    marker = tmp_path / osess.SESSIONS_SUBDIR / f"{osess._this_host()}_{os.getpid()}.json"
    assert json.loads(marker.read_text())["pid"] == os.getpid()
    assert osess.other_open_sessions(str(tmp_path)) == []


def test_unwritable_project_does_not_break_opening(tmp_path):
    osess.register_open_session(str(tmp_path / "missing" / "deeper" / "project_config.yaml"))  # creates or ignores
    assert osess.other_open_sessions(str(tmp_path / "nowhere")) == []


def test_heartbeat_keeps_a_long_session_alive(tmp_path):
    m = write_marker(tmp_path, "zimmer-win-pc", 1234, datetime.datetime.now() - datetime.timedelta(hours=5))
    info = json.loads(m.read_text())
    info["heartbeat"] = datetime.datetime.now().isoformat()
    m.write_text(json.dumps(info))
    assert [s["host"] for s in osess.other_open_sessions(str(tmp_path))] == ["zimmer-win-pc"]


def test_own_marker_has_a_heartbeat(tmp_path):
    osess.register_open_session(str(tmp_path))
    marker = tmp_path / osess.SESSIONS_SUBDIR / f"{osess._this_host()}_{os.getpid()}.json"
    assert "heartbeat" in json.loads(marker.read_text())
