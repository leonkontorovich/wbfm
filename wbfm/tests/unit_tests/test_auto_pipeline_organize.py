"""`organize` (loose microscope folders -> <DDMMYYYY>/<worm>/ + config.yaml) and `summary` stages of the go runner"""
import sys
from pathlib import Path

import pytest
import yaml

REPO_ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, str(REPO_ROOT / "automation"))

import auto_pipeline as ap  # noqa: E402

TTX7_TIMING = {"n_volumes": 2500, "n_planes": 23, "volume_ms": 480.16, "minutes": 20.007}  # measured 2026-12-11


@pytest.mark.parametrize("name, worm, strain", [
    ("TTX7_1", "TTX7_worm1", "TTX7"),
    ("TTX7_INO_3", "TTX7_INO_worm3", "TTX7_INO"),
    ("ZIM2165_1", "ZIM2165_worm1", "ZIM2165"),
    ("Control_worm2", "Control_worm2", "Control"),
    ("Litworm4", "Lit_worm4", "Lit"),
    ("ZIM2165", "ZIM2165", "ZIM2165"),  # strain digits are not a worm number
])
def test_worm_and_strain(name, worm, strain):
    assert ap.worm_and_strain(name) == (worm, strain)


def test_config_from_measured_timing():
    text, warnings = ap.acquisition_config("TTX7_INO", TTX7_TIMING)
    cfg = yaml.safe_load(text)
    assert warnings == []
    assert cfg["exposure_time"] == 20 and cfg["recording_length_minutes"] == 20 and cfg["strain"] == "TTX7_INO"
    assert cfg["num_flyback_planes_discarded"] == 2 and cfg["num_z_planes"] == 22 and cfg["z_step_size"] == 1.5


def test_other_exposure_is_taken_from_the_timing():
    text, warnings = ap.acquisition_config("X", dict(TTX7_TIMING, volume_ms=288.1, minutes=12.0))
    assert yaml.safe_load(text)["exposure_time"] == 12 and warnings == []


@pytest.mark.parametrize("measured, fragment", [
    (None, "could not read"),
    (dict(TTX7_TIMING, volume_ms=500.0), "not 24 whole-ms frames"),
    (dict(TTX7_TIMING, n_planes=33), "33 planes"),
])
def test_inconsistent_or_unknown_timing_is_flagged(measured, fragment):
    _, warnings = ap.acquisition_config("X", measured)
    assert any(fragment in w for w in warnings)


def make_flat(folder: Path, *bases):
    for b in bases:
        for ch in ("_Ch0", "_Ch1"):
            (folder / (b + ch)).mkdir(parents=True)
            (folder / (b + ch) / f"{b}{ch}_NDTiffStack.tif").write_bytes(b"x")


def test_organize_moves_pairs_and_writes_configs(tmp_path, monkeypatch, capsys):
    monkeypatch.setattr(ap, "measure_acquisition", lambda ch0: TTX7_TIMING)
    make_flat(tmp_path, "2026-12-11_10-27_TTX7_1", "2026-12-11_12-20_TTX7_INO_1")
    plan = ap.organize_flat_recordings(tmp_path)
    assert not any(e["problem"] for e in plan)
    worm = tmp_path / "11122026" / "TTX7_INO_worm1"
    assert (worm / "2026-12-11_12-20_TTX7_INO_1_Ch0" / "2026-12-11_12-20_TTX7_INO_1_Ch0_NDTiffStack.tif").exists()
    assert (worm / "2026-12-11_12-20_TTX7_INO_1_Ch1").is_dir()
    assert yaml.safe_load((worm / "config.yaml").read_text())["strain"] == "TTX7_INO"
    assert f"BATCH:\t{tmp_path / '11122026'}" in capsys.readouterr().out
    # the result is what the runner expects
    assert [w.name for w in ap.discover_worm_folders(tmp_path / "11122026")] != []
    ap.sanitize_raw_folder(worm, dry_run=True)


def test_organize_dry_run_changes_nothing(tmp_path, monkeypatch):
    monkeypatch.setattr(ap, "measure_acquisition", lambda ch0: TTX7_TIMING)
    make_flat(tmp_path, "2026-12-11_10-27_TTX7_1")
    before = sorted(p.name for p in tmp_path.rglob("*"))
    ap.organize_flat_recordings(tmp_path, dry_run=True)
    assert sorted(p.name for p in tmp_path.rglob("*")) == before


def test_organize_leaves_unpaired_and_clashing_recordings(tmp_path, monkeypatch):
    monkeypatch.setattr(ap, "measure_acquisition", lambda ch0: TTX7_TIMING)
    make_flat(tmp_path, "2026-12-11_10-27_TTX7_1", "2026-12-11_10-59_TTX7_1")  # same worm name twice
    (tmp_path / "2026-12-11_11-00_TTX7_5_Ch0").mkdir()  # no _Ch1
    plan = {e["base"]: e for e in ap.organize_flat_recordings(tmp_path)}
    assert plan["2026-12-11_10-27_TTX7_1"]["problem"] == ""
    assert "already exists" in plan["2026-12-11_10-59_TTX7_1"]["problem"]
    assert "no matching _Ch1" in plan["2026-12-11_11-00_TTX7_5"]["problem"]
    assert (tmp_path / "2026-12-11_10-59_TTX7_1_Ch0").is_dir()  # left in place
    assert (tmp_path / "2026-12-11_11-00_TTX7_5_Ch0").is_dir()


def make_project(folder: Path, *files):
    folder.mkdir(parents=True)
    (folder / "project_config.yaml").write_text("x: 1\n")
    for f in files:
        (folder / f).parent.mkdir(parents=True, exist_ok=True)
        if f.endswith(".zarr"):
            (folder / f).mkdir()
        else:
            (folder / f).write_bytes(b"x")
    return folder


@pytest.mark.parametrize("files, n_jobs, expected", [
    ((), 2, "Preprocessing / segmentation"),
    (("1-segmentation/metadata.pickle", "1-segmentation/masks.zarr"), 1, "Segmentation done; tracking"),
    (("4-traces/green_traces.h5",), 1, "Traces ready; computing Barlow embedding"),
    (("PIPELINE_COMPLETE.flag",), 0, "Done"),
    (("PIPELINE_FAILED.flag", "PIPELINE_COMPLETE.flag"), 0, "FAILED"),
    ((), 0, "NO cluster jobs running"),
])
def test_project_stage(tmp_path, files, n_jobs, expected):
    assert expected in ap.project_stage(make_project(tmp_path / "p", *files), n_jobs)


def test_add_dashboard_root_only_once(tmp_path, monkeypatch):
    monkeypatch.setattr(ap, "DASHBOARD_ROOTS_FILE", tmp_path / ".custom_roots.json")
    assert ap.add_dashboard_root(tmp_path / "TTX7_immob") is True
    assert ap.add_dashboard_root(tmp_path / "TTX7_immob") is False
    assert ap.dashboard_search_roots() == [tmp_path / "TTX7_immob"]


# --- notify ---------------------------------------------------------------------------------------------------------

def notify_setup(tmp_path, monkeypatch, squeue_lines):
    import types
    monkeypatch.setattr(ap, "run_ssh_cmd", lambda *a, **k: types.SimpleNamespace(returncode=0, stdout="\n".join(squeue_lines), stderr=""))
    monkeypatch.setattr(ap, "win_to_linux_path", lambda p: "/lisc/x/" + Path(p).name)
    folder = tmp_path / "TTX7_immob"
    projects = []
    for name, job in (("w1", "101"), ("w2", "102")):
        p = make_project(folder / name)
        (p / "snakemake").mkdir()
        (p / "snakemake" / ap.MASTER_JOBID_FILE).write_text(job + "\n")
        projects.append(p)
    return projects


def job(jid):
    return f"{jid}|wbfm_x|RUNNING|1:00|node|/lisc/somewhere"


def test_notify_first_run_records_only_then_reports_changes(tmp_path, monkeypatch):
    sent, state = [], tmp_path / "state.json"
    send = lambda title, msg: sent.append((title, msg))  # noqa: E731
    w1, w2 = notify_setup(tmp_path, monkeypatch, [job("101"), job("102")])
    assert ap.notify_project_changes(state, send, [w1, w2]) == [] and state.exists()

    (w1 / "PIPELINE_COMPLETE.flag").write_text("x")  # w1 done, w2 still running
    monkeypatch.setattr(ap, "run_ssh_cmd", lambda *a, **k: __import__("types").SimpleNamespace(returncode=0, stdout=job("102"), stderr=""))
    ap.notify_project_changes(state, send, [w1, w2])
    assert sent == [("WBFM - TTX7_immob", "1 finished: w1")]

    (w2 / "PIPELINE_COMPLETE.flag").write_text("x")
    monkeypatch.setattr(ap, "run_ssh_cmd", lambda *a, **k: __import__("types").SimpleNamespace(returncode=0, stdout="", stderr=""))
    ap.notify_project_changes(state, send, [w1, w2])
    assert sent[1:] == [("WBFM - TTX7_immob", "1 finished: w2"), ("WBFM - TTX7_immob", "All 2 projects are finished")]

    ap.notify_project_changes(state, send, [w1, w2])  # nothing new: silent
    assert len(sent) == 3


def test_notify_reports_failed_and_stopped(tmp_path, monkeypatch):
    sent, state = [], tmp_path / "state.json"
    send = lambda title, msg: sent.append(msg)  # noqa: E731
    w1, w2 = notify_setup(tmp_path, monkeypatch, [job("101"), job("102")])
    ap.notify_project_changes(state, send, [w1, w2])
    (w1 / "PIPELINE_FAILED.flag").write_text("main=1 barlow=0")
    monkeypatch.setattr(ap, "run_ssh_cmd", lambda *a, **k: __import__("types").SimpleNamespace(returncode=0, stdout="", stderr=""))
    ap.notify_project_changes(state, send, [w1, w2])
    assert sorted(sent) == ["1 FAILED: w1", "1 stopped without finishing (no cluster jobs): w2"]


def test_notify_judges_nothing_when_the_cluster_is_unreachable(tmp_path, monkeypatch):
    sent, state = [], tmp_path / "state.json"
    w1, w2 = notify_setup(tmp_path, monkeypatch, [job("101"), job("102")])
    ap.notify_project_changes(state, lambda t, m: sent.append(m), [w1, w2])
    before = state.read_text()
    monkeypatch.setattr(ap, "run_ssh_cmd", lambda *a, **k: __import__("types").SimpleNamespace(returncode=255, stdout="", stderr="no route"))
    assert ap.notify_project_changes(state, lambda t, m: sent.append(m), [w1, w2]) == []
    assert sent == [] and state.read_text() == before  # not mistaken for "stopped"
