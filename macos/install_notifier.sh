#!/usr/bin/env bash
# Installs a macOS LaunchAgent that starts "WBFM Notifier.app" (`wbsegmentation notify`) every 30 minutes and at login:
# a notification when
# WBFM projects finish, fail or stop without finishing, and when a whole projects folder is done. The first run asks you
# once to let "WBFM Notifier" access the Documents folder (the repo) and network volumes (the share): allow both.
# Watched: the folders in .custom_roots.json and LeonK/Analysis*. Log: ~/Library/Logs/WBFM/notify.log.
# Remove again with:  bash macos/install_notifier.sh --uninstall
set -euo pipefail

macos_dir="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")" && pwd)"
repo_root="$(dirname "$macos_dir")"
label="com.zimmerlab.wbfm.notify"
plist="$HOME/Library/LaunchAgents/$label.plist"
log="$HOME/Library/Logs/WBFM/notify.log"

launchctl bootout "gui/$(id -u)/$label" 2> /dev/null || true
if [ "${1:-}" = "--uninstall" ]; then
    rm -f "$plist"
    echo "Removed $label"
    exit 0
fi

notifier="$HOME/Applications/WBFM Notifier.app"
[ -d "$notifier" ] || bash "$macos_dir/build_app.sh"
mkdir -p "$HOME/Library/LaunchAgents" "$(dirname "$log")"
cat > "$plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>$label</string>
    <key>ProgramArguments</key>
    <array>
        <string>$notifier/Contents/MacOS/applet</string>
    </array>
    <key>StartInterval</key>
    <integer>1800</integer>
    <key>RunAtLoad</key>
    <true/>
    <key>EnvironmentVariables</key>
    <dict>
        <key>PATH</key>
        <string>$HOME/.local/bin:/usr/local/bin:/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin</string>
    </dict>
    <key>StandardOutPath</key>
    <string>$log</string>
    <key>StandardErrorPath</key>
    <string>$log</string>
    <key>ProcessType</key>
    <string>Background</string>
</dict>
</plist>
EOF
plutil -lint "$plist" > /dev/null
launchctl bootstrap "gui/$(id -u)" "$plist"
echo "Installed $label: checks every 30 min; log $log"
