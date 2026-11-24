-- "Classroom Panel": starts server.py in the background and opens it in the browser.
-- Stay-open applet: while it is in the Dock the panel runs; Quit stops the server.

property labRoot : "__ROOT__"
property labURL : "http://localhost:8765"
global serverPID

on run
	set serverPID to ""
	try
		if not serverUp() then
			set envPart to ""
			if not hasPassword() then
				set envPart to "LAB_PASSWORD=" & quoted form of askPassword() & " "
			end if
			-- ";" not "&&": only python goes to the background, so do shell script returns at once.
			set serverPID to do shell script "cd " & quoted form of labRoot & "; mkdir -p data; " & envPart & ¬
				"nohup /usr/bin/python3 server.py > data/server.log 2>&1 < /dev/null & echo $!"
			repeat 60 times
				if serverUp() then exit repeat
				delay 0.25
			end repeat
			if not serverUp() then
				set logTail to do shell script "tail -5 " & quoted form of (labRoot & "/data/server.log") & " 2>/dev/null || true"
				display alert "The panel did not start" message logTail as critical
				quit
				return
			end if
		end if
		open location labURL
	on error number -128 -- user pressed Cancel
		quit
	end try
end run

on reopen
	open location labURL
end reopen

on idle
	return 60
end idle

on quit
	try
		if serverPID is not "" then do shell script "kill " & serverPID & " 2>/dev/null || true"
	end try
	continue quit
end quit

on serverUp()
	try
		do shell script "/usr/bin/curl -s -o /dev/null --max-time 1 " & labURL & "/"
		return true
	on error
		return false
	end try
end serverUp

on hasPassword()
	try
		do shell script "/usr/bin/grep -q password_hash " & quoted form of (labRoot & "/data/config.json")
		return true
	on error
		return false
	end try
end hasPassword

on askPassword()
	repeat
		set a to text returned of (display dialog "First run. Choose a password for the panel (at least 6 characters):" default answer "" with hidden answer with title "Classroom Panel" buttons {"Cancel", "Continue"} default button "Continue" cancel button "Cancel")
		set b to text returned of (display dialog "Repeat the password:" default answer "" with hidden answer with title "Classroom Panel" buttons {"Cancel", "Done"} default button "Done" cancel button "Cancel")
		considering case
			set same to (a = b)
		end considering
		if same and (length of a) ≥ 6 then return a
		display alert "The passwords don’t match or are shorter than 6 characters."
	end repeat
end askPassword
