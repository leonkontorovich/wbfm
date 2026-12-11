#!/usr/bin/env bash
# Creates (or updates) the macOS Python environment for the WBFM dashboard / Trace Explorer: the Mac counterpart of the
# Windows `gui_only` conda env, built with uv from conda-environments/gui_only.yaml (conda packages mapped to their
# PyPI names). wbfm itself, and imutils + centerline_behavior_annotation from sibling clones of this repo, are
# installed editable, so a `git pull` in those repos is picked up without reinstalling.
set -euo pipefail

macos_dir="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
repo_root="$(dirname "$macos_dir")"
venv="${WBFM_GUI_VENV:-$HOME/.venvs/wbfm_gui}"
uv_bin="$(command -v uv || echo "$HOME/.local/bin/uv")"

# Package list from gui_only.yaml: conda dependencies (renamed where PyPI differs) + its pip section.
# (Written to a file first: macOS's bash 3.2 mangles a here-document inside a process substitution.)
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cat > "$tmp/packages.py" << 'EOF'
import sys, yaml
conda_to_pypi = {"pytables": "tables", "pyqt": "PyQt5"}
skip = {"python", "pip"}
for dep in yaml.safe_load(open(sys.argv[1]))["dependencies"]:
    if isinstance(dep, dict):
        for p in dep.get("pip", []):
            print(p.split("#")[0].strip())
    else:
        name = dep.split("=")[0].strip()
        if name not in skip:
            print(conda_to_pypi.get(name, name))
EOF
"$uv_bin" run --quiet --no-project --with pyyaml python "$tmp/packages.py" "$repo_root/conda-environments/gui_only.yaml" \
    > "$tmp/packages.txt"
packages=()
while IFS= read -r line; do [ -n "$line" ] && packages+=("$line"); done < "$tmp/packages.txt"
[ "${#packages[@]}" -gt 0 ] || { echo "No packages found in gui_only.yaml" >&2; exit 1; }

[ -x "$venv/bin/python" ] || "$uv_bin" venv --python 3.11 "$venv"
VIRTUAL_ENV="$venv" "$uv_bin" pip install "${packages[@]}"
VIRTUAL_ENV="$venv" "$uv_bin" pip install --no-deps -e "$repo_root"
for sibling in imutils centerline_behavior_annotation; do
    if [ -d "$repo_root/../$sibling" ]; then
        VIRTUAL_ENV="$venv" "$uv_bin" pip install --no-deps -e "$repo_root/../$sibling"
    else
        echo "WARNING: $repo_root/../$sibling not found; clone https://github.com/Zimmer-lab/$sibling next to wbfm" >&2
    fi
done
echo "GUI environment ready: $venv"
