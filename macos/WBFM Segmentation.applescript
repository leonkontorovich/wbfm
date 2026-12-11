-- WBFM Segmentation: double-clickable macOS front end for wbsegmentation.sh (segmentation + tracking + traces on LISC).
-- Build with macos/build_app.sh (it fills in __WBFM_ROOT__). Double-click to choose what to do, or drop a folder on the
-- icon: a folder of new recordings is submitted, a folder of projects shows their progress.

property wbfmRoot : "__WBFM_ROOT__"
property scratchRoot : "/Volumes/scratch/neurobiology/zimmer"
property leonk : "/Volumes/scratch/neurobiology/zimmer/LeonK"
property appTitle : "WBFM Segmentation"

on run
	if not shareMounted() then return
	set choice to button returned of (display dialog "Whole-brain segmentation, tracking and traces on the LISC cluster." & return & return & ¬
		"Submit Recordings: pick the folder with the new _Ch0/_Ch1 recordings." & return & ¬
		"Check Progress: pick a folder of projects (e.g. TTX7_immob)." with title appTitle ¬
		buttons {"Cancel", "Check Progress…", "Submit Recordings…"} default button 3 with icon note)
	if choice is "Submit Recordings…" then
		submitRecordings(choose folder with prompt "Choose the folder with the new recordings (the _Ch0/_Ch1 folders):" default location (POSIX file leonk as alias))
	else
		checkProgress(choose folder with prompt "Choose a projects folder (e.g. TTX7_immob):" default location (POSIX file leonk as alias))
	end if
end run

on open droppedItems
	if not shareMounted() then return
	set f to item 1 of droppedItems
	set p to POSIX path of f
	if (do shell script "ls -d " & quoted form of p & "*/project_config.yaml " & quoted form of p & "project_config.yaml 2>/dev/null | head -1") is not "" then
		checkProgress(f)
	else
		submitRecordings(f)
	end if
end open

-- ---------------------------------------------------------------------------------------------------------------------

on submitRecordings(f)
	set folderPath to stripSlash(POSIX path of f)
	if folderPath does not start with scratchRoot then
		display dialog "The recordings must be on the scratch share (" & scratchRoot & "), so the cluster can read them." with title appTitle buttons {"OK"} default button 1 with icon stop
		return
	end if

	-- 1. Loose _Ch0/_Ch1 folders -> <DDMMYYYY>/<worm>/ with config.yaml
	showProgress("Reading the recordings…", "Measuring volumes and frame timing (a few seconds per recording)")
	set r to runLauncher("organize " & quoted form of folderPath & " --dry-run")
	set planText to item 1 of r
	set batches to {}
	if planText starts with "No loose" then
		set end of batches to folderPath -- already organized into worm folders
	else
		set msg to planText & return & return & "Move these into worm folders and write their config.yaml?" & return & ¬
			"Folder and .tif names are not changed. To fix a name (e.g. a typo), Cancel, rename the _Ch0 AND _Ch1 folder in Finder, and start again."
		if item 2 of r is 2 then set msg to msg & return & "Recordings marked NOT MOVED are left where they are."
		display dialog msg with title appTitle & " - new recordings" buttons {"Cancel", "Organize"} default button 2
		set r to runLauncher("organize " & quoted form of folderPath)
		repeat with l in paragraphs of (item 1 of r)
			if l starts with "BATCH:" then set end of batches to stripSlash(text 8 thru -1 of l)
		end repeat
		if batches is {} then
			display dialog "Nothing was organized:" & return & return & (item 1 of r) with title appTitle buttons {"OK"} default button 1 with icon stop
			return
		end if
	end if

	-- 2. Where the projects go (default: <recordings folder>_immob next to it)
	set rawRoot to folderPath
	if isDateName(lastPart(rawRoot)) then set rawRoot to parentOf(rawRoot)
	set outParent to parentOf(rawRoot) & "/" & lastPart(rawRoot) & "_immob"
	set b to button returned of (display dialog "Projects will be created in:" & return & return & outParent with title appTitle ¬
		buttons {"Cancel", "Choose Another…", "OK"} default button 3)
	if b is "Choose Another…" then set outParent to stripSlash(POSIX path of (choose folder with prompt "Choose where the projects should be created:" default location (POSIX file parentOf(rawRoot) as alias)))

	-- 3. Immobilized or freely moving
	set mode to button returned of (display dialog "Are these immobilized recordings?" & return & return & ¬
		"Immobilized: up to 220 neurons per volume (the whole animal incl. tail is in view)." with title appTitle ¬
		buttons {"Cancel", "Freely Moving", "Immobilized"} default button 3)
	set extra to " --add-to-dashboard"
	if mode is "Immobilized" then set extra to extra & " --immobilized"

	set batchList to ""
	repeat with bt in batches
		set batchList to batchList & "   " & bt & return
	end repeat
	display dialog "Submit to the cluster:" & return & batchList & return & "Projects:  " & outParent & return & "Type:  " & mode & return & return & ¬
		"Recordings that already have a project are skipped." with title appTitle buttons {"Cancel", "Submit"} default button 2

	-- 4. Submit (runs in the background; the progress window follows the log)
	do shell script "mkdir -p " & quoted form of outParent
	set logPath to outParent & "/wbsegmentation_" & (do shell script "date +%Y%m%d-%H%M%S") & ".log"
	repeat with bt in batches
		runInBackground(quoted form of (bt as text) & " --output-parent " & quoted form of outParent & extra, logPath)
	end repeat

	-- 5. Summary
	set msg to submissionSummary(logPath)
	set b to button returned of (display dialog msg with title appTitle buttons {"Open Log", "Open Projects Folder", "OK"} default button 3)
	if b is "Open Log" then do shell script "open -e " & quoted form of logPath
	if b is "Open Projects Folder" then do shell script "open " & quoted form of outParent
end submitRecordings

on checkProgress(f)
	set p to stripSlash(POSIX path of f)
	repeat
		showProgress("Asking the cluster…", lastPart(p))
		set r to runLauncher("summary " & quoted form of p)
		set b to button returned of (display dialog (item 1 of r) with title appTitle & " - " & lastPart(p) buttons {"Open Folder", "Refresh", "OK"} default button 3)
		if b is "Open Folder" then
			do shell script "open " & quoted form of p
			exit repeat
		else if b is "OK" then
			exit repeat
		end if
	end repeat
end checkProgress

-- ---------------------------------------------------------------------------------------------------------------------

on runInBackground(args, logPath)
	-- Runs `wbsegmentation <args>` in the background, appending to logPath; the progress window follows the log
	set exitPath to logPath & ".exit"
	do shell script "rm -f " & quoted form of exitPath & "; (" & launcherCmd() & " " & args & " >> " & quoted form of logPath & ¬
		" 2>&1; echo $? > " & quoted form of exitPath & ") > /dev/null 2>&1 &"
	repeat
		delay 2
		set nDone to (do shell script "awk '/Dispatched master Slurm job/{n++} END{print n+0}' " & quoted form of logPath & " 2>/dev/null || echo 0") as integer
		set current to do shell script "grep -o 'Processing: .*' " & quoted form of logPath & " 2>/dev/null | tail -1 | cut -c13- || true"
		showProgress("Submitting to the cluster…  (" & nDone & " submitted)", "Now: " & current & "   - creating the project and its Slurm job takes ~40 s per worm")
		if (do shell script "test -f " & quoted form of exitPath & " && echo yes || echo no") is "yes" then exit repeat
	end repeat
	do shell script "rm -f " & quoted form of exitPath
end runInBackground

on submissionSummary(logPath)
	set submitted to do shell script "grep '•' " & quoted form of logPath & " | sed 's/.*• *//' || true"
	set problems to do shell script "grep -E 'FAILED|ERROR|Skipping|NOT set|will re-run' " & quoted form of logPath & " | sed 's/^.*| //' || true"
	if submitted is not "" then
		set msg to "Submitted:" & return & submitted & return & return & ¬
			"Expect traces in about 9-13 h and finished projects in about 10-14 h (longer if the cluster queue is busy). Use Check Progress in this app to follow them."
	else
		set msg to "Nothing new was submitted."
	end if
	if problems is not "" then set msg to msg & return & return & "Needs attention:" & return & problems
	return msg
end submissionSummary

on launcherCmd()
	return quoted form of (wbfmRoot & "/wbsegmentation.sh")
end launcherCmd

on runLauncher(args)
	-- {output, exit code}; output without the cluster's ssh warnings and log timestamps
	set out to do shell script "out=$(" & launcherCmd() & " " & args & " 2>&1); code=$?; printf '%s\\n' \"$out\" | grep -v '^\\*\\*' | sed -E 's/^[0-9:]{8} \\| [A-Z]+ *\\| //'; echo \"EXIT=$code\""
	set lastLine to paragraph -1 of out
	set code to (text 6 thru -1 of lastLine) as integer
	if (count of paragraphs of out) > 1 then
		set body to text 1 thru -((length of lastLine) + 2) of out
	else
		set body to ""
	end if
	if code is not in {0, 2} then
		display dialog "Something went wrong:" & return & return & body with title appTitle buttons {"OK"} default button 1 with icon stop
		error number -128
	end if
	return {body, code}
end runLauncher

on shareMounted()
	if (do shell script "test -d " & quoted form of scratchRoot & " && echo yes || echo no") is "yes" then return true
	set b to button returned of (display dialog "The scratch share is not connected." & return & return & "Connect to smb://samba.lisc.univie.ac.at/scratch, then start this app again." with title appTitle ¬
		buttons {"Cancel", "Connect"} default button 2 with icon caution)
	if b is "Connect" then open location "smb://samba.lisc.univie.ac.at/scratch"
	return false
end shareMounted

on showProgress(title, detail)
	set progress total steps to -1
	set progress description to title
	set progress additional description to detail
end showProgress

on stripSlash(p)
	if p ends with "/" and length of p > 1 then return text 1 thru -2 of p
	return p
end stripSlash

on lastPart(p)
	set AppleScript's text item delimiters to "/"
	set x to last text item of p
	set AppleScript's text item delimiters to ""
	return x
end lastPart

on parentOf(p)
	set AppleScript's text item delimiters to "/"
	set x to (text items 1 thru -2 of p) as text
	set AppleScript's text item delimiters to ""
	return x
end parentOf

on isDateName(n)
	return (do shell script "echo " & quoted form of n & " | grep -Eq '^[0-9]{6,8}$' && echo yes || echo no") is "yes"
end isDateName
