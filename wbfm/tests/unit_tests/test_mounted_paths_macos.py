"""Cluster / Windows paths stored in project configs resolve to the macOS SMB mount (/Volumes/scratch)"""
import pytest

from wbfm.utils.general import utils_filenames as uf


@pytest.mark.parametrize("raw, mac", [
    ("/lisc/data/scratch/neurobiology/zimmer/LeonK/TTX7/w1_Ch0", "/Volumes/scratch/neurobiology/zimmer/LeonK/TTX7/w1_Ch0"),
    ("/lisc/scratch/neurobiology/zimmer/x", "/Volumes/scratch/neurobiology/zimmer/x"),
    ("//samba.lisc.univie.ac.at/scratch/neurobiology/zimmer/x", "/Volumes/scratch/neurobiology/zimmer/x"),
    (r"Z:\neurobiology\zimmer\LeonK\Lit_immob", "/Volumes/scratch/neurobiology/zimmer/LeonK/Lit_immob"),
    (r"Z:\LeonK\Lit_immob", "/Volumes/scratch/neurobiology/zimmer/LeonK/Lit_immob"),
    ("/lisc/data/scratchy/x", None),  # only whole path components
    ("/Users/me/x", None),
])
def test_scratch_path_on_mac(raw, mac):
    assert uf._scratch_path_on_mac(raw) == mac


def test_resolution_uses_the_mac_mount(tmp_path, monkeypatch):
    mount = tmp_path / "scratch"
    (mount / "neurobiology" / "zimmer" / "LeonK").mkdir(parents=True)
    monkeypatch.setattr(uf, "MAC_SCRATCH_MOUNT", str(mount))
    monkeypatch.setattr(uf.sys, "platform", "darwin")
    raw = "/lisc/data/scratch/neurobiology/zimmer/LeonK/project_config.yaml"  # parent exists on the "mount"
    assert uf.resolve_mounted_path_in_current_os(raw) == str(mount / "neurobiology/zimmer/LeonK/project_config.yaml")


def test_other_platforms_are_unchanged(monkeypatch):
    monkeypatch.setattr(uf.sys, "platform", "linux")
    raw = "/lisc/data/scratch/neurobiology/zimmer/does/not/exist.yaml"
    assert uf.resolve_mounted_path_in_current_os(raw).startswith("/lisc/")
