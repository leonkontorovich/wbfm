#!/usr/bin/env bash
# Builds "WBFM Dashboard.app" (double-clickable launcher for the dashboard / Trace Explorer, like launch_wbfm_gui.bat)
# into ~/Applications with a shortcut on the Desktop, and the background "WBFM Notifier.app" (see install_notifier.sh). Needs the GUI environment: bash macos/setup_gui_env.sh.
# Run again after `git pull` if macos/ changed, or after moving the repo (the app calls this repo's scripts).
set -euo pipefail

macos_dir="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
repo_root="$(dirname "$macos_dir")"
app="$HOME/Applications/WBFM Dashboard.app"

tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
sed "s|__WBFM_ROOT__|$repo_root|" "$macos_dir/WBFM Dashboard.applescript" > "$tmp/app.applescript"

mkdir -p "$HOME/Applications"
rm -rf "$app"
osacompile -o "$app" "$tmp/app.applescript"

# The dashboard's own icon (wbfm/gui/icons/wbfm_dashboard.ico) instead of the generic script icon
ico="$repo_root/wbfm/gui/icons/wbfm_dashboard.ico"
if [ -f "$ico" ] && sips -s format icns "$ico" --out "$tmp/applet.icns" > /dev/null 2>&1; then
    cp "$tmp/applet.icns" "$app/Contents/Resources/applet.icns"
    codesign --force --sign - "$app" > /dev/null 2>&1 || true  # re-seal after changing a resource
    touch "$app"
fi

# Background notifier: no Dock icon (LSUIElement); started by the LaunchAgent from install_notifier.sh
notifier="$HOME/Applications/WBFM Notifier.app"
sed "s|__WBFM_ROOT__|$repo_root|" "$macos_dir/WBFM Notifier.applescript" > "$tmp/notifier.applescript"
rm -rf "$notifier"
osacompile -o "$notifier" "$tmp/notifier.applescript"
plutil -replace LSUIElement -bool true "$notifier/Contents/Info.plist"
[ -f "$tmp/applet.icns" ] && cp "$tmp/applet.icns" "$notifier/Contents/Resources/applet.icns"
codesign --force --sign - "$notifier" > /dev/null 2>&1 || true
echo "Built: $notifier"

ln -sfn "$app" "$HOME/Desktop/WBFM Dashboard"
echo "Built: $app"
echo "Desktop shortcut: $HOME/Desktop/WBFM Dashboard"
