#!/usr/bin/env bash
# Builds "WBFM Segmentation.app" (double-clickable front end for wbsegmentation.sh) into ~/Applications and puts a
# shortcut on the Desktop. Run again after `git pull` if the .applescript changed. The app calls this repo's
# wbsegmentation.sh, so the repo must stay where it is when you build (rebuild after moving it).
set -euo pipefail

macos_dir="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
repo_root="$(dirname "$macos_dir")"
app_dir="$HOME/Applications"
app="$app_dir/WBFM Segmentation.app"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
sed "s|__WBFM_ROOT__|$repo_root|" "$macos_dir/WBFM Segmentation.applescript" > "$tmp/app.applescript"

mkdir -p "$app_dir"
rm -rf "$app"
osacompile -o "$app" "$tmp/app.applescript"
ln -sfn "$app" "$HOME/Desktop/WBFM Segmentation"
echo "Built: $app"
echo "Desktop shortcut: $HOME/Desktop/WBFM Segmentation"
