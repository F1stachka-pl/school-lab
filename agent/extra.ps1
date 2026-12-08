# extra.ps1 - newer commands of the classroom agent. labctl.ps1 hands over every command
# it does not know itself, and calls "restrict-apply" and "ensure" at boot and every
# 15 minutes. Kept apart from labctl.ps1: a mistake here never breaks status or updates.
#   heartbeat             loop (task labctl-heartbeat, SYSTEM): tells the panel every 10 s
#                         that this PC is alive and its address
#   ensure                creates and starts the heartbeat task
#   restrict KEY on|off   student access: on = blocked. Keys: settings terminal taskmgr
#                         regedit run winkeys usb
#   restrict-apply        writes the student access settings into the student's registry
#   open-url BASE64       opens a web page in the student's session
#   blank on BASE64|off   black full screen with a message on the student's screen
#   close-apps            closes every program the student has open
#   signin                full-screen sign-in window for the class journal in the student's
#                         session; it closes when the panel has the student's name
# ASCII only: Windows PowerShell 5.1 reads files without a BOM in the legacy code page.
param(
  [Parameter(Position = 0)][string]$Command = '',
  [Parameter(Position = 1, ValueFromRemainingArguments = $true)][string[]]$Rest = @()
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

$Dir = 'C:\ProgramData\labctl'
$UserDir = 'C:\ProgramData\labctl-user'
$RestrictFile = "$Dir\restrict.json"
$Conf = $null
try { $Conf = Get-Content "$Dir\config.json" -Raw | ConvertFrom-Json } catch { }
$Student = 'student'
if ($Conf -and $Conf.student) { $Student = [string]$Conf.student }

function Get-AccountName([string]$sid) {   # localized group and account names
  (New-Object Security.Principal.SecurityIdentifier $sid).Translate([Security.Principal.NTAccount]).Value
}

function New-StateMutex {
  # The SYSTEM task "refresh" usually creates this mutex first. With the default DACL that
  # shuts out labadmin over SSH ("Access to the path 'Global\labctl-state' is denied"):
  # give SYSTEM and Administrators full control, whoever creates it. Same as labctl.ps1.
  $sec = New-Object Security.AccessControl.MutexSecurity
  foreach ($sid in 'S-1-5-18', 'S-1-5-32-544') {
    $id = New-Object Security.Principal.SecurityIdentifier $sid
    $sec.AddAccessRule((New-Object Security.AccessControl.MutexAccessRule($id, 'FullControl', 'Allow')))
  }
  $created = $false
  New-Object Threading.Mutex($false, 'Global\labctl-state', [ref]$created, $sec)
}

function Get-ConsoleUser {
  $u = (Get-CimInstance Win32_ComputerSystem).UserName
  if ($u) { return ($u -replace '^.*\\', '') }
  return ''
}

function From-Base64([string]$s) {
  [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($s))
}

function Set-Reg([string]$key, [string]$name, $value, [string]$type = 'REG_DWORD') {
  & reg.exe add $key /v $name /t $type /d $value /f | Out-Null
}

# Runs $body with the root of the student's registry: loaded now, or loaded from NTUSER.DAT.
function Invoke-StudentHive([scriptblock]$body, $arg) {
  $u = Get-LocalUser -Name $Student -ErrorAction SilentlyContinue
  if (-not $u) { return }
  $sid = $u.SID.Value
  if (Test-Path "Registry::HKEY_USERS\$sid") { & $body "HKU\$sid" $arg; return }   # signed in now
  $p = Get-CimInstance Win32_UserProfile -Filter "SID='$sid'"
  if (-not $p -or -not (Test-Path "$($p.LocalPath)\NTUSER.DAT")) { return }   # no profile yet
  cmd.exe /c "reg.exe load HKU\LabStudent `"$($p.LocalPath)\NTUSER.DAT`" >nul 2>&1" | Out-Null
  if ($LASTEXITCODE -ne 0) { return }
  try { & $body 'HKU\LabStudent' $arg } finally {
    [gc]::Collect(); Start-Sleep -Milliseconds 300
    & reg.exe unload 'HKU\LabStudent' | Out-Null
  }
}

# Starts a program in the signed-in student's session through a task of the Users group
# (the same way the live screen starts). The task stays for the next call.
function Invoke-InSession([string]$task, [string]$exe, [string]$arguments) {
  if (-not (Get-ConsoleUser)) { throw 'no one is signed in' }
  $users = New-ScheduledTaskPrincipal -GroupId (Get-AccountName 'S-1-5-32-545') -RunLevel Limited
  $set = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances Parallel
  $act = New-ScheduledTaskAction -Execute $exe -Argument $arguments
  Register-ScheduledTask -TaskName $task -Principal $users -Settings $set -Action $act -Force | Out-Null
  Start-ScheduledTask -TaskName $task
}

# ---------- student access ----------
# $true = blocked. Defaults: what the agent always did before the switches existed.

$RestrictKeys = @('settings', 'terminal', 'taskmgr', 'regedit', 'run', 'winkeys', 'usb')
$RestrictDefaults = @{ settings = $true; terminal = $false; taskmgr = $false; regedit = $true; run = $false; winkeys = $true; usb = $false }

function Get-Restrict {
  $r = @{}
  foreach ($k in $RestrictKeys) { $r[$k] = [bool]$RestrictDefaults[$k] }
  if (Test-Path $RestrictFile) {
    try {
      $saved = Get-Content $RestrictFile -Raw | ConvertFrom-Json
      foreach ($p in $saved.PSObject.Properties) { if ($RestrictKeys -contains $p.Name) { $r[$p.Name] = [bool]$p.Value } }
    } catch { }
  }
  return $r
}

function Save-Restrict($r) {
  $o = [ordered]@{}
  foreach ($k in $RestrictKeys) { $o[$k] = [bool]$r[$k] }
  [IO.File]::WriteAllText($RestrictFile, ($o | ConvertTo-Json), (New-Object Text.UTF8Encoding $false))
}

function Apply-Restrict {
  $r = Get-Restrict
  Invoke-StudentHive {
    param($root, $r)
    $bit = @{ $true = 1; $false = 0 }
    $exp = "$root\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer"
    $usys = "$root\Software\Microsoft\Windows\CurrentVersion\Policies\System"
    # Settings: Settings app, Control Panel, wallpaper, themes, display.
    $s = $bit[[bool]$r['settings']]
    Set-Reg $exp NoControlPanel $s
    Set-Reg "$root\Software\Microsoft\Windows\CurrentVersion\Policies\ActiveDesktop" NoChangingWallPaper $s
    Set-Reg $exp NoThemesTab $s
    Set-Reg $usys NoDispCPL $s
    Set-Reg $usys DisableRegistryTools $bit[[bool]$r['regedit']]
    Set-Reg $usys DisableTaskMgr $bit[[bool]$r['taskmgr']]
    Set-Reg $exp NoWinKeys $bit[[bool]$r['winkeys']]
    Set-Reg $exp NoRun $bit[[bool]$r['run']]
    # Terminal: Command Prompt (batch files still run) and PowerShell windows.
    $t = [bool]$r['terminal']
    Set-Reg "$root\Software\Policies\Microsoft\Windows\System" DisableCMD $(if ($t) { 2 } else { 0 })
    Set-Reg $exp DisallowRun $bit[$t]
    $i = 1
    foreach ($exe in @('powershell.exe', 'powershell_ise.exe', 'pwsh.exe', 'wt.exe')) {
      Set-Reg "$exp\DisallowRun" ([string]$i) $exe 'REG_SZ'; $i++
    }
    # USB drives and other removable storage (the student only; admins keep access).
    Set-Reg "$root\Software\Policies\Microsoft\Windows\RemovableStorageDevices" Deny_All $bit[[bool]$r['usb']]
  } $r
  Write-Launchers ([bool]$r['terminal'])
}

# VBScript launchers of the hidden scripts in the student's session (screen, blank screen).
# WScript.Shell.Run goes through ShellExecute, which obeys DisallowRun: with Terminal blocked
# the student may not start powershell.exe that way, and the live screen would stop. Exec
# starts it directly; the price is a console that flashes for a moment.
function Write-Launchers([bool]$blocked) {
  $list = @(
    @('shot.vbs', 'user-task.ps1', '', 'True'),
    @('stream.vbs', 'user-task.ps1', ' stream', 'True'),
    @('blank.vbs', 'blank.ps1', '', 'False'),
    @('signin.vbs', 'signin.ps1', '', 'False'))
  foreach ($x in $list) {
    $cmd = 'powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File ""' + "$UserDir\$($x[1])" + '""' + $x[2]
    if ($blocked) { $vbs = 'CreateObject("WScript.Shell").Exec "' + $cmd + '"' }
    else { $vbs = 'CreateObject("WScript.Shell").Run "' + $cmd + '", 0, ' + $x[3] }
    $vbs += "`r`n"
    $f = "$UserDir\$($x[0])"
    $old = ''
    if (Test-Path $f) { $old = [IO.File]::ReadAllText($f) }
    if ($old -ne $vbs) { [IO.File]::WriteAllText($f, $vbs, [Text.Encoding]::ASCII) }
  }
}

function Cmd-Restrict {
  if ($Rest.Count -lt 2 -or $RestrictKeys -notcontains $Rest[0] -or $Rest[1] -notin 'on', 'off') {
    throw ('restrict ' + ($RestrictKeys -join '|') + ' on|off')
  }
  $m = New-StateMutex
  $held = $false
  try { $held = $m.WaitOne(120000) } catch [Threading.AbandonedMutexException] { $held = $true }
  try {
    $r = Get-Restrict
    $r[$Rest[0]] = ($Rest[1] -eq 'on')
    Save-Restrict $r
    Apply-Restrict
  } finally { if ($held) { $m.ReleaseMutex() }; $m.Dispose() }
  Write-Host "$($Rest[0]) $(if ($Rest[1] -eq 'on') { 'blocked' } else { 'allowed' })"
}

# ---------- heartbeat ----------

function Get-LanAddress {
  foreach ($nic in [Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
    if ($nic.OperationalStatus -ne 'Up') { continue }
    $p = $nic.GetIPProperties()
    $gw = @($p.GatewayAddresses | Where-Object { $_.Address.AddressFamily -eq 'InterNetwork' -and $_.Address.ToString() -ne '0.0.0.0' })
    if (-not $gw.Count) { continue }
    $a = @($p.UnicastAddresses | Where-Object { $_.Address.AddressFamily -eq 'InterNetwork' }) | Select-Object -First 1
    if ($a) {
      $mac = ($nic.GetPhysicalAddress().ToString() -replace '(..)(?!$)', '$1:').ToLower()
      return @{ ip = $a.Address.ToString(); mac = $mac }
    }
  }
  return @{ ip = ''; mac = '' }
}

# Update without labctl.ps1, in its own process: also repairs a broken labctl.ps1.
function Start-SelfUpdate {
  $ps = "`$c = Get-Content '$Dir\config.json' -Raw | ConvertFrom-Json; " +
    "[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12; " +
    "`$t = (Invoke-WebRequest -UseBasicParsing -Uri (`$c.server + '/bootstrap.ps1?t=' + `$c.token) -TimeoutSec 120).Content; " +
    "& ([scriptblock]::Create(`$t)) update"
  $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($ps))
  Start-Process powershell.exe -WindowStyle Hidden -ArgumentList "-NoProfile -NonInteractive -ExecutionPolicy Bypass -EncodedCommand $enc"
}

# Two teachers run their own copy of the panel (same data/ folder, so the same token) on
# two Macs, and the Macs get their addresses by DHCP. When the panel in config.json stops
# answering, look for any panel in this PC's /24 network that accepts our token.
function Find-Panel($cfg) {
  $me = (Get-LanAddress).ip
  if (-not $me) { return $null }
  $port = 8765
  try { $u = [uri]$cfg.server; if ($u.Port -gt 0) { $port = $u.Port } } catch { }
  $pre = $me.Substring(0, $me.LastIndexOf('.') + 1)
  $socks = @{}
  foreach ($i in 1..254) {
    $ip = $pre + $i
    if ($ip -eq $me) { continue }
    $c = New-Object Net.Sockets.TcpClient
    try { [void]$c.BeginConnect($ip, $port, $null, $null); $socks[$ip] = $c } catch { $c.Close() }
  }
  Start-Sleep -Seconds 8   # classroom Wi-Fi: a connect to the Mac can take 3 s and more
  $open = @()
  foreach ($ip in $socks.Keys) {
    $c = $socks[$ip]
    try { if ($c.Connected) { $open += $ip } } catch { }
    try { $c.Close() } catch { }
  }
  foreach ($ip in $open) {
    $url = "http://$($ip):$port"
    try {
      $r = Invoke-WebRequest -UseBasicParsing -Uri ($url + '/agent/build?t=' + $cfg.token) -TimeoutSec 15
      if ($r.StatusCode -eq 200) { return $url }
    } catch { }
  }
  return $null
}

# Points the agent and the student's screen stream at another panel, then registers there
# (registration also hands that panel this PC's screen key, which the heartbeat needs).
function Switch-Panel([string]$url) {
  $f = "$Dir\config.json"
  $c = Get-Content $f -Raw | ConvertFrom-Json
  $c.server = $url
  [IO.File]::WriteAllText($f, ($c | ConvertTo-Json), [Text.Encoding]::ASCII)
  $sf = "$UserDir\screen.json"
  if (Test-Path $sf) {
    try {
      $s = Get-Content $sf -Raw | ConvertFrom-Json
      $s.server = $url
      [IO.File]::WriteAllText($sf, ($s | ConvertTo-Json), [Text.Encoding]::ASCII)
    } catch { }
  }
  $addr = Get-LanAddress
  $key = (Get-Content "$Dir\screen.key" -Raw).Trim()
  $body = @{ token = $c.token; name = $env:COMPUTERNAME.ToLower(); ip = $addr.ip; mac = $addr.mac; fresh = $false
            screen_key = $key } | ConvertTo-Json -Compress
  try { Invoke-RestMethod -UseBasicParsing -Method Post -Uri ($url + '/api/register') -ContentType 'application/json' -Body $body -TimeoutSec 8 | Out-Null } catch { }
}

function Cmd-Heartbeat {
  $created = $false
  $mutex = New-Object Threading.Mutex($true, 'Global\labctl-heartbeat', [ref]$created)
  if (-not $created) { return }   # already running
  $me = $PSCommandPath
  $stamp = (Get-Item $me).LastWriteTimeUtc
  [IO.File]::WriteAllText("$Dir\heartbeat.stamp", [string]$stamp.Ticks, [Text.Encoding]::ASCII)
  $n = 0
  $fails = 0        # heartbeats in a row with no answer from the panel
  $lastScan = [datetime]::MinValue
  while ($true) {
    if ((Get-Item $me).LastWriteTimeUtc -ne $stamp) { break }   # agent updated: "ensure" starts the new one
    try {
      if ($fails -ge 3 -and ((Get-Date) - $lastScan).TotalSeconds -ge 120) {
        $lastScan = Get-Date
        $found = Find-Panel $cfg
        if ($found -and $found -ne $cfg.server) { Switch-Panel $found; $n = 0; $fails = 0 }
      }
      if ($n % 30 -eq 0) {   # every 5 minutes: the panel address may change
        $cfg = Get-Content "$Dir\config.json" -Raw | ConvertFrom-Json
        $key = (Get-Content "$Dir\screen.key" -Raw).Trim()
        $build = ''
        if (Test-Path "$Dir\build.txt") { $build = (Get-Content "$Dir\build.txt" -Raw).Trim() }
      }
      $n++
      $addr = Get-LanAddress
      $body = @{ ip = $addr.ip; mac = $addr.mac; user = (Get-ConsoleUser); build = $build } | ConvertTo-Json -Compress
      $url = $cfg.server + '/api/heartbeat?name=' + $env:COMPUTERNAME.ToLower() + '&k=' + $key
      # With a timeout: a panel that accepts but never answers must not stop the loop.
      $resp = Invoke-RestMethod -UseBasicParsing -Method Post -Uri $url -Body $body -ContentType 'application/json' -TimeoutSec 8
      $fails = 0
      if ($resp.run -eq 'self-update') { Start-SelfUpdate }
      elseif ($resp.run -eq 'signin') { try { Cmd-Signin } catch { } }
    } catch {
      # Only "nobody answers" counts. An HTTP error (403: this panel has no screen key
      # for us yet) means the panel is there: registering again fixes it.
      $we = $_.Exception
      while ($we -and -not ($we -is [Net.WebException])) { $we = $we.InnerException }
      if ($we -and $we.Response) {
        $fails = 0
        if ($cfg -and $n % 30 -eq 1) { try { Switch-Panel $cfg.server } catch { } }
      } else { $fails++ }
    }
    Start-Sleep -Seconds 10
  }
  $mutex.ReleaseMutex()
}

function Cmd-Ensure {
  $task = 'labctl-heartbeat'
  if (-not (Get-ScheduledTask -TaskName $task -ErrorAction SilentlyContinue)) {
    $sys = New-ScheduledTaskPrincipal -UserId (Get-AccountName 'S-1-5-18') -LogonType ServiceAccount -RunLevel Highest
    $set = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable `
      -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 1)
    $act = New-ScheduledTaskAction -Execute 'powershell.exe' `
      -Argument "-NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$Dir\extra.ps1`" heartbeat"
    Register-ScheduledTask -TaskName $task -Principal $sys -Settings $set -Action $act -Trigger (New-ScheduledTaskTrigger -AtStartup) -Force | Out-Null
    Write-Host 'heartbeat task created'
  }
  if ((Get-ScheduledTask -TaskName $task).State -eq 'Running') {
    $now = [string](Get-Item "$Dir\extra.ps1").LastWriteTimeUtc.Ticks
    $ran = ''
    if (Test-Path "$Dir\heartbeat.stamp") { $ran = (Get-Content "$Dir\heartbeat.stamp" -Raw).Trim() }
    if ($ran -eq $now) { return }   # running the current code
    # Old code after an update: the loop sees the new file and ends within 10 s.
    for ($i = 0; $i -lt 15 -and (Get-ScheduledTask -TaskName $task).State -eq 'Running'; $i++) { Start-Sleep -Seconds 1 }
    if ((Get-ScheduledTask -TaskName $task).State -eq 'Running') { Stop-ScheduledTask -TaskName $task; Start-Sleep -Seconds 2 }
  }
  Start-ScheduledTask -TaskName $task
}

# ---------- student session ----------

function Cmd-OpenUrl {
  $url = (From-Base64 ($Rest -join '')).Trim()
  if ($url -notmatch '^https?://[^\s"]+$') { throw 'not a web address' }
  Invoke-InSession 'labctl-user-open' 'explorer.exe' "`"$url`""
  Write-Host "opened $url"
}

$BlankText = "$UserDir\blank.txt"

# Runs in the student's session. Closes only when the panel removes blank.txt.
$BlankScript = @'
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$flag = 'C:\ProgramData\labctl-user\blank.txt'
if (-not (Test-Path $flag)) { exit 0 }
$created = $false
$mutex = New-Object Threading.Mutex($true, 'Local\labctl-blank', [ref]$created)
if (-not $created) { exit 0 }
$text = (Get-Content $flag -Raw -Encoding UTF8).Trim()
$forms = New-Object System.Collections.ArrayList
foreach ($scr in [System.Windows.Forms.Screen]::AllScreens) {
  $f = New-Object System.Windows.Forms.Form
  $f.FormBorderStyle = 'None'
  $f.StartPosition = 'Manual'
  $f.Bounds = $scr.Bounds
  $f.TopMost = $true
  $f.ShowInTaskbar = $false
  $f.BackColor = [System.Drawing.Color]::Black
  $l = New-Object System.Windows.Forms.Label
  $l.Dock = 'Fill'
  $l.TextAlign = 'MiddleCenter'
  $l.ForeColor = [System.Drawing.Color]::White
  $l.Font = New-Object System.Drawing.Font('Segoe UI', 40)
  $l.Text = $text
  $f.Controls.Add($l)
  # Alt+F4 does nothing; sign-out, restart and shutdown still close it.
  $f.add_FormClosing({ param($s, $e) if ($e.CloseReason -eq 'UserClosing' -and (Test-Path $flag)) { $e.Cancel = $true } })
  [void]$forms.Add($f)
}
$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 700
$timer.add_Tick({
  if (-not (Test-Path $flag)) {
    $timer.Stop()
    foreach ($x in $forms) { $x.Close() }
    [System.Windows.Forms.Application]::ExitThread()
    return
  }
  foreach ($x in $forms) { $x.TopMost = $true; $x.Activate() }
})
foreach ($x in $forms) { $x.Show() }
$timer.Start()
[System.Windows.Forms.Application]::Run()
'@

function Cmd-Blank {
  if ($Rest.Count -ge 1 -and $Rest[0] -eq 'off') {
    Remove-Item $BlankText -Force -ErrorAction SilentlyContinue
    Write-Host 'screen back'
    return
  }
  $text = ''
  if ($Rest.Count -ge 2) { $text = (From-Base64 $Rest[1]).Trim() }
  [IO.File]::WriteAllText($BlankText, $text, (New-Object Text.UTF8Encoding $true))
  [IO.File]::WriteAllText("$UserDir\blank.ps1", $BlankScript, [Text.Encoding]::ASCII)
  $r = Get-Restrict
  Write-Launchers ([bool]$r['terminal'])
  if (-not (Get-ConsoleUser)) { Write-Host 'no one is signed in: nothing to cover'; return }
  Invoke-InSession 'labctl-user-blank' 'wscript.exe' "//B //Nologo `"$UserDir\blank.vbs`""
  Write-Host 'screen blanked'
}

# Runs in the student's session. The texts come from the panel (this file stays ASCII).
# Asks the panel every 3 s whether it still needs a name: closes when the student signed in,
# when the teacher marked the PC or ended the lesson, and after 2 minutes without the panel.
$SigninScript = @'
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
$created = $false
$mutex = New-Object Threading.Mutex($true, 'Local\labctl-signin', [ref]$created)
if (-not $created) { exit 0 }
$cfg = Get-Content 'C:\ProgramData\labctl-user\screen.json' -Raw | ConvertFrom-Json
$q = "name=$($cfg.name)&k=$($cfg.key)"
$web = New-Object System.Net.WebClient
$web.Encoding = [Text.Encoding]::UTF8
function Get-State { $web.DownloadString("$($cfg.server)/signin?$q") | ConvertFrom-Json }
try { $st = Get-State } catch { exit 0 }
if (-not $st.need) { exit 0 }
$done = $false
$fails = 0
$f = New-Object System.Windows.Forms.Form
$f.FormBorderStyle = 'None'
$f.StartPosition = 'Manual'
$f.Bounds = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
$f.TopMost = $true
$f.ShowInTaskbar = $false
$f.BackColor = [System.Drawing.Color]::FromArgb(28, 28, 30)
$f.KeyPreview = $true
$w = 720
$x = [int](($f.Width - $w) / 2)
$y = [int]($f.Height / 2) - 190
function Add-Label([string]$text, [int]$top, [float]$size, $color) {
  $l = New-Object System.Windows.Forms.Label
  $l.Text = $text
  $l.ForeColor = $color
  $l.Font = New-Object System.Drawing.Font('Segoe UI', $size)
  $l.SetBounds($x, $top, $w, [int]($size * 2.4))
  $l.TextAlign = 'MiddleCenter'
  $f.Controls.Add($l)
  return $l
}
$white = [System.Drawing.Color]::White
$grey = [System.Drawing.Color]::FromArgb(170, 170, 176)
[void](Add-Label $st.title $y 30 $white)
[void](Add-Label ($st.klasa + $(if ($st.lesson) { '  -  ' + $st.lesson } else { '' })) ($y + 80) 16 $grey)
[void](Add-Label $st.label ($y + 140) 14 $white)
$box = New-Object System.Windows.Forms.TextBox
$box.Font = New-Object System.Drawing.Font('Segoe UI', 22)
$box.SetBounds($x, $y + 180, $w, 50)
$box.AutoCompleteMode = 'Suggest'
$box.AutoCompleteSource = 'CustomSource'
$src = New-Object System.Windows.Forms.AutoCompleteStringCollection
foreach ($n in @($st.names)) { [void]$src.Add([string]$n) }
$box.AutoCompleteCustomSource = $src
$f.Controls.Add($box)
[void](Add-Label $st.hint ($y + 240) 12 $grey)
$err = Add-Label '' ($y + 280) 14 ([System.Drawing.Color]::FromArgb(255, 105, 97))
$btn = New-Object System.Windows.Forms.Button
$btn.Text = $st.button
$btn.Font = New-Object System.Drawing.Font('Segoe UI', 16)
$btn.SetBounds([int]($x + ($w - 240) / 2), $y + 340, 240, 56)
$btn.BackColor = [System.Drawing.Color]::FromArgb(31, 111, 214)
$btn.ForeColor = $white
$btn.FlatStyle = 'Flat'
$f.Controls.Add($btn)
$f.AcceptButton = $btn
$send = {
  $t = $box.Text.Trim()
  if (-not $t) { $box.Focus(); return }
  $btn.Enabled = $false
  try {
    $web.Headers['Content-Type'] = 'application/json; charset=utf-8'
    $r = $web.UploadString("$($cfg.server)/signin?$q", 'POST', (@{ text = $t } | ConvertTo-Json -Compress)) | ConvertFrom-Json
    if ($r.ok) {
      $err.ForeColor = [System.Drawing.Color]::FromArgb(48, 209, 88)
      $err.Text = [string]$r.msg
      $f.Refresh()
      Start-Sleep -Milliseconds 1500
      $script:done = $true
      $f.Close()
      return
    }
    $err.Text = [string]$r.error
  } catch { $err.Text = $_.Exception.Message }
  $btn.Enabled = $true
  $box.Focus()
}
$btn.add_Click($send)
# Alt+F4 does nothing; sign-out, restart and shutdown still close it.
$f.add_FormClosing({ param($s, $e) if ($e.CloseReason -eq 'UserClosing' -and -not $script:done) { $e.Cancel = $true } })
$timer = New-Object System.Windows.Forms.Timer
$timer.Interval = 3000
$timer.add_Tick({
  try { $s2 = Get-State; $script:fails = 0; if (-not $s2.need) { $script:done = $true; $f.Close(); return } }
  catch { $script:fails++; if ($script:fails -ge 40) { $script:done = $true; $f.Close(); return } }
  $f.TopMost = $true
  if (-not $f.ContainsFocus) { $f.Activate(); $box.Focus() }
})
$f.add_Shown({ $f.Activate(); $box.Focus() })
$timer.Start()
[System.Windows.Forms.Application]::Run($f)
'@

function Cmd-Signin {
  [IO.File]::WriteAllText("$UserDir\signin.ps1", $SigninScript, [Text.Encoding]::ASCII)
  $r = Get-Restrict
  Write-Launchers ([bool]$r['terminal'])
  if (-not (Get-ConsoleUser)) { Write-Host 'no one is signed in'; return }
  Invoke-InSession 'labctl-user-signin' 'wscript.exe' "//B //Nologo `"$UserDir\signin.vbs`""
  Write-Host 'sign-in window shown'
}

function Cmd-CloseApps {
  # Windows' own processes in the student's session stay, so the desktop keeps working.
  $keep = @('explorer', 'sihost', 'ctfmon', 'ShellExperienceHost', 'StartMenuExperienceHost', 'SearchUI', 'SearchApp',
    'RuntimeBroker', 'taskhostw', 'dllhost', 'conhost', 'svchost', 'fontdrvhost', 'dwm', 'winlogon', 'csrss',
    'smartscreen', 'TextInputHost', 'ApplicationFrameHost', 'SystemSettingsBroker', 'backgroundTaskHost',
    'LockApp', 'SecurityHealthSystray', 'SettingSyncHost', 'UserOOBEBroker', 'dasHost', 'wscript', 'audiodg',
    'SearchProtocolHost', 'SearchFilterHost', 'WmiPrvSE', 'MicrosoftEdgeUpdate', 'igfxEM', 'RtkAudUService64')
  $lines = @{}
  foreach ($p in Get-CimInstance Win32_Process) { $lines[[int]$p.ProcessId] = [string]$p.CommandLine }
  $n = 0
  foreach ($p in @(Get-Process -IncludeUserName)) {
    if (-not $p.UserName -or ($p.UserName -replace '^.*\\', '') -ne $Student) { continue }
    if ($keep -contains $p.ProcessName) { continue }
    if ($lines[[int]$p.Id] -match 'labctl-user') { continue }   # live screen and blank screen
    try { Stop-Process -Id $p.Id -Force; Write-Host "closed $($p.ProcessName)"; $n++ } catch { }
  }
  Write-Host "$n program(s) closed"
}

switch ($Command) {
  'heartbeat' { Cmd-Heartbeat }
  'ensure' { Cmd-Ensure }
  'restrict' { Cmd-Restrict }
  'restrict-apply' { Apply-Restrict }
  'open-url' { Cmd-OpenUrl }
  'blank' { Cmd-Blank }
  'close-apps' { Cmd-CloseApps }
  'signin' { Cmd-Signin }
  default { throw "unknown command: $Command" }
}
exit 0
