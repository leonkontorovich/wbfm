#!/usr/bin/env bash
# macOS counterpart of wbsegmentation.bat: runs wbsegmentation.py (automation/auto_pipeline.py) from a Mac.
# Needs: uv (https://docs.astral.sh/uv/), `ssh lisc` configured, and the scratch share mounted at /Volumes/scratch
# (Finder > Go > Connect to Server > smb://samba.lisc.univie.ac.at/scratch). All compute runs on the cluster.
#
# Install once as a command:  ln -s "$PWD/wbsegmentation.sh" ~/.local/bin/wbsegmentation
# Usage (same as on Windows; Z:\..., /lisc/... and /Volumes/scratch/... paths are all accepted):
#   wbsegmentation "/Volumes/scratch/neurobiology/zimmer/LeonK/<batch>" --output-parent "<projects folder>" --immobilized
#   wbsegmentation sanitize "<raw batch>" --dry-run
#   wbsegmentation status|verify "<project folder>"
#   wbsegmentation organize "<folder with loose _Ch0/_Ch1 folders>" [--dry-run]
#   wbsegmentation summary "<projects folder>"
# Double-clickable version: macos/build_app.sh builds "WBFM Segmentation.app".
# Optional per-machine settings (gitignored): launcher_settings.local.sh next to this file, e.g.
#   export WBFM_RAW_ROOT=/Volumes/scratch/neurobiology/zimmer/LeonK/raw_incoming
set -euo pipefail

here="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
if [ -f "$here/launcher_settings.local.sh" ]; then
    # shellcheck source=/dev/null
    source "$here/launcher_settings.local.sh"
fi

uv_bin="$(command -v uv || true)"
[ -n "$uv_bin" ] || uv_bin="$HOME/.local/bin/uv"
if [ ! -x "$uv_bin" ]; then
    echo "wbsegmentation: uv not found; install it from https://docs.astral.sh/uv/" >&2
    exit 1
fi

cmd=("$uv_bin" run --quiet --no-project --python 3.12 --with pyyaml --with pandas --with openpyxl --with ndtiff
     python "$here/wbsegmentation.py" "$@")
# Keep the Mac awake while projects are created and jobs submitted (a batch takes a few minutes)
if command -v caffeinate > /dev/null; then
    exec caffeinate -i "${cmd[@]}"
fi
exec "${cmd[@]}"
