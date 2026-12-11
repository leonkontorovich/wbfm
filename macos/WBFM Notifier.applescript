-- WBFM Notifier: background app (no Dock icon) started every 30 min by the LaunchAgent from install_notifier.sh.
-- Runs `wbsegmentation notify --print` and shows its notifications. It is an app (not a plain script) because macOS
-- only lets apps read ~/Documents (where the repo lives) from the background, after you allow it once.
-- Built by macos/build_app.sh, which fills in __WBFM_ROOT__.

property wbfmRoot : "__WBFM_ROOT__"

on run
	set logPath to POSIX path of (path to home folder) & "Library/Logs/WBFM/notify.log"
	try
		set out to do shell script "mkdir -p \"$HOME/Library/Logs/WBFM\"; echo \"--- $(date)\" >> " & quoted form of logPath & "; /bin/bash " & ¬
			quoted form of (wbfmRoot & "/wbsegmentation.sh") & " notify --print 2>> " & quoted form of logPath
	on error errMsg
		do shell script "echo " & quoted form of ("ERROR: " & errMsg) & " >> " & quoted form of logPath
		return
	end try
	repeat with l in paragraphs of out
		if l starts with "NOTIFY" then
			set AppleScript's text item delimiters to tab
			set parts to text items of l
			set AppleScript's text item delimiters to ""
			if (count of parts) ≥ 3 then display notification (item 3 of parts) with title (item 2 of parts) sound name "Glass"
			do shell script "echo " & quoted form of ("Notified: " & (item 2 of parts) & " | " & (item 3 of parts)) & " >> " & quoted form of logPath
		end if
	end repeat
end run
