#!/usr/bin/env bash
# Runs the WBFM dashboard (launch_gui.py) for "WBFM Dashboard.app" - the macOS counterpart of launch_wbfm_gui.bat.
# With a project folder (or project_config.yaml) as argument it opens that recording's Trace Explorer directly.
# Output goes to ~/Library/Logs/WBFM/; if the GUI exits with an error, an alert says so (like the Windows message box).
set -uo pipefail

repo_root="$(cd "$(dirname "$(readlink -f "${BASH_SOURCE[0]}")")/.." && pwd)"
if [ -f "$repo_root/launcher_settings.local.sh" ]; then
    # shellcheck source=/dev/null
    source "$repo_root/launcher_settings.local.sh"
fi
python_exe="${WBFM_GUI_PYTHON:-$HOME/.venvs/wbfm_gui/bin/python}"

log_dir="$HOME/Library/Logs/WBFM"
mkdir -p "$log_dir"
find "$log_dir" -name 'dashboard_*.log' -mtime +14 -delete 2>/dev/null
log="$log_dir/dashboard_$(date +%Y%m%d-%H%M%S).log"

cd "$repo_root" || exit 1
echo "launch_gui.py $*" > "$log"
"$python_exe" -X utf8 "$repo_root/launch_gui.py" "$@" >> "$log" 2>&1
rc=$?
if [ "$rc" -ne 0 ]; then
    osascript - "$rc" "$log" > /dev/null 2>&1 << 'EOF'
on run argv
	set b to button returned of (display alert "WBFM Dashboard closed with an error (code " & item 1 of argv & ")" message ¬
		"The details are at the end of the log:" & return & item 2 of argv as critical buttons {"Open Log", "OK"} default button 2)
	if b is "Open Log" then do shell script "open -e " & quoted form of (item 2 of argv)
end run
EOF
fi
exit "$rc"
