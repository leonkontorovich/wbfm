-- WBFM Dashboard: double-clickable macOS launcher for the recording dashboard / Trace Explorer (launch_gui.py),
-- the counterpart of launch_wbfm_gui.bat. Drop a project folder on the icon to open its Trace Explorer directly.
-- Built by macos/build_app.sh, which fills in __WBFM_ROOT__.

property wbfmRoot : "__WBFM_ROOT__"
property scratchRoot : "/Volumes/scratch/neurobiology/zimmer"
property appTitle : "WBFM Dashboard"

on run
	launchGui("")
end run

on open droppedItems
	launchGui(POSIX path of (item 1 of droppedItems))
end open

on launchGui(projectPath)
	set pythonExe to (do shell script "echo ${WBFM_GUI_PYTHON:-$HOME/.venvs/wbfm_gui/bin/python}")
	if (do shell script "test -x " & quoted form of pythonExe & " && echo yes || echo no") is "no" then
		display dialog "The GUI's Python environment is missing:" & return & pythonExe & return & return & ¬
			"Create it once with:  bash macos/setup_gui_env.sh  (in the wbfm repo)." with title appTitle buttons {"OK"} default button 1 with icon stop
		return
	end if
	if (do shell script "test -d " & quoted form of scratchRoot & " && echo yes || echo no") is "no" then
		set b to button returned of (display dialog "The scratch share is not connected, so the recordings cannot be opened." & return & return & ¬
			"Connect to smb://samba.lisc.univie.ac.at/scratch, then open " & appTitle & " again." with title appTitle ¬
			buttons {"Cancel", "Connect"} default button 2 with icon caution)
		if b is "Connect" then open location "smb://samba.lisc.univie.ac.at/scratch"
		return
	end if
	set args to ""
	if projectPath is not "" then set args to " " & quoted form of projectPath
	-- Runs on after this app quits; run_dashboard.sh logs to ~/Library/Logs/WBFM and alerts on errors
	do shell script "nohup " & quoted form of (wbfmRoot & "/macos/run_dashboard.sh") & args & " > /dev/null 2>&1 &"
end launchGui
