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
# macOS names a non-bundled app in the Dock and menu bar after its executable: start Python through a link called
# "WBFM Dashboard" in the same bin/ folder (so the venv is still found); the Trace Explorer it opens inherits it
named_exe="$(dirname "$python_exe")/WBFM Dashboard"
if [ -x "$python_exe" ] && { [ -L "$named_exe" ] || ln -s "$(basename "$python_exe")" "$named_exe" 2> /dev/null; }; then
    python_exe="$named_exe"
fi

log_dir="$HOME/Library/Logs/WBFM"
mkdir -p "$log_dir"
find "$log_dir" -name 'dashboard_*.log' -mtime +14 -delete 2>/dev/null
log="$log_dir/dashboard_$(date +%Y%m%d-%H%M%S).log"

cd "$repo_root" || exit 1
echo "launch_gui.py $*" > "$log"
"$python_exe" -X utf8 "$repo_root/launch_gui.py" "$@" >> "$log" 2>&1
rc=$?
echo "exit code $rc" >> "$log"
# Stopped on purpose (logout, Force Quit, kill: SIGHUP/SIGINT/SIGKILL/SIGTERM = 129/130/137/143) is not an error;
# a real crash (e.g. SIGABRT 134, SIGSEGV 139) or a Python error (1) is
case "$rc" in
    0|129|130|137|143) ;;
    *)
    osascript - "$rc" "$log" > /dev/null 2>&1 << 'EOF'
on run argv
	set b to button returned of (display alert "WBFM Dashboard closed with an error (code " & item 1 of argv & ")" message ¬
		"The details are at the end of the log:" & return & item 2 of argv as critical buttons {"Open Log", "OK"} default button 2)
	if b is "Open Log" then do shell script "open -e " & quoted form of (item 2 of argv)
end run
EOF
    ;;
esac
exit "$rc"
