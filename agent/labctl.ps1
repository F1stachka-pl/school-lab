# labctl.ps1 - classroom PC agent for Windows 10. Runs as an administrator: the admin
# panel connects over SSH as labadmin and calls C:\ProgramData\labctl\labctl.cmd.
# State lives in C:\ProgramData\labctl, so internet/lock settings survive reboots.
# ASCII only: Windows PowerShell 5.1 reads files without a BOM in the legacy code page.
param(
  [Parameter(Position = 0)][string]$Command = '',
  [Parameter(Position = 1, ValueFromRemainingArguments = $true)][string[]]$Rest = @()
)
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$AgentVersion = 7
$Dir = 'C:\ProgramData\labctl'
$UserDir = 'C:\ProgramData\labctl-user'
$ConfFile = "$Dir\config.json"
$StateFile = "$Dir\state.json"
$Template = "$Dir\template"
$TmpDir = "$Dir\tmp"
$RuleGroup = 'labctl'
$Safer = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Safer\CodeIdentifiers'
$AppxPolicy = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\Appx'
# Profile folders that "snapshot" saves and "reset" restores.
$ProfileFolders = @('Desktop', 'Documents', 'Downloads', 'Pictures', 'Music', 'Videos', 'AppData\Roaming\Code\User')

function Die([string]$msg) { [Console]::Error.WriteLine("labctl: $msg"); exit 1 }

function Read-Json([string]$path) {
  if (Test-Path $path) { try { return (Get-Content $path -Raw | ConvertFrom-Json) } catch { } }
  return $null
}

function Write-Json([string]$path, $obj) {
  [IO.File]::WriteAllText($path, ($obj | ConvertTo-Json -Depth 8), (New-Object Text.UTF8Encoding $false))
}

# JSON with non-ASCII characters escaped, so the SSH console code page cannot break it.
function ConvertTo-AsciiJson($obj) {
  $s = $obj | ConvertTo-Json -Compress
  [regex]::Replace($s, '[^\x00-\x7f]', { param($m) '\u{0:x4}' -f [int][char]$m.Value })
}

$Conf = Read-Json $ConfFile
if (-not $Conf) { $Conf = [pscustomobject]@{ server = ''; token = ''; student = 'student' } }
$Student = if ($Conf.student) { [string]$Conf.student } else { 'student' }
New-Item -ItemType Directory -Force $TmpDir | Out-Null

function Get-State {
  $s = Read-Json $StateFile
  $net = 'on'; $lock = 'off'; $wl = @()
  if ($s) {
    if ($s.net) { $net = [string]$s.net }
    if ($s.lock) { $lock = [string]$s.lock }
    if ($s.whitelist) { $wl = @($s.whitelist | ForEach-Object { [string]$_ }) }
  }
  @{ net = $net; lock = $lock; whitelist = $wl }
}

function Save-State($st) { Write-Json $StateFile $st }

# ---------- sessions ----------

# Signed-in users from quser: objects with User and Id.
function Get-Sessions {
  $lines = @(cmd.exe /c 'quser 2>nul')
  foreach ($l in ($lines | Select-Object -Skip 1)) {
    $t = $l.Trim().TrimStart('>') -split '\s+'
    if ($t.Count -lt 2) { continue }
    $id = $t | Select-Object -Skip 1 | Where-Object { $_ -match '^\d+$' } | Select-Object -First 1
    if ($id) { [pscustomobject]@{ User = $t[0]; Id = [int]$id } }
  }
}

function Get-ConsoleUser {
  $u = (Get-CimInstance Win32_ComputerSystem).UserName
  if ($u) { return ($u -replace '^.*\\', '') }
  return ''
}

function Get-StudentProfilePath {
  $user = Get-LocalUser -Name $Student -ErrorAction SilentlyContinue
  if (-not $user) { return $null }
  $p = Get-CimInstance Win32_UserProfile -Filter "SID='$($user.SID.Value)'"
  if ($p) { return $p.LocalPath }
  return $null
}

# ---------- internet (Windows Firewall) ----------
# Internet off = outbound block rules for every address outside the local network and
# the allowed sites. Block rules win over any allow rule. DNS (port 53) stays open so
# names still resolve. IPv6 internet addresses are blocked; browsers fall back to IPv4.

function ConvertTo-Num([string]$ip) {
  $b = ([Net.IPAddress]::Parse($ip)).GetAddressBytes()
  [int64]$b[0] * 16777216 + [int64]$b[1] * 65536 + [int64]$b[2] * 256 + [int64]$b[3]
}

function ConvertFrom-Num([int64]$n) {
  '{0}.{1}.{2}.{3}' -f (($n -shr 24) -band 255), (($n -shr 16) -band 255), (($n -shr 8) -band 255), ($n -band 255)
}

function New-Range([string]$cidr) {
  $ip, $len = $cidr -split '/'
  $start = ConvertTo-Num $ip
  $size = [int64][math]::Pow(2, 32 - [int]$len)
  [pscustomobject]@{ S = $start; E = $start + $size - 1 }
}

function Get-BlockRanges([string[]]$allowIps) {
  $allow = New-Object System.Collections.Generic.List[object]
  foreach ($c in '0.0.0.0/8', '10.0.0.0/8', '127.0.0.0/8', '169.254.0.0/16', '172.16.0.0/12', '192.168.0.0/16', '224.0.0.0/3') {
    $allow.Add((New-Range $c))
  }
  foreach ($ip in $allowIps) { $n = ConvertTo-Num $ip; $allow.Add([pscustomobject]@{ S = $n; E = $n }) }
  $out = New-Object System.Collections.Generic.List[string]
  [int64]$next = 0
  foreach ($r in ($allow | Sort-Object S)) {
    if ($r.S -gt $next) {
      $a = ConvertFrom-Num $next; $b = ConvertFrom-Num ($r.S - 1)
      if ($a -eq $b) { $out.Add($a) } else { $out.Add("$a-$b") }
    }
    if ($r.E + 1 -gt $next) { $next = $r.E + 1 }
  }
  if ($next -le 4294967295) { $out.Add((ConvertFrom-Num $next) + '-255.255.255.255') }
  $out.Add('2000::/3')
  return , $out.ToArray()
}

function Resolve-Whitelist([string[]]$domains) {
  $ips = @{}
  foreach ($dom in $domains) {
    foreach ($d in @($dom, "www.$dom")) {
      try {
        foreach ($a in [Net.Dns]::GetHostAddresses($d)) {
          if ($a.AddressFamily -eq 'InterNetwork') { $ips[$a.ToString()] = 1 }
        }
      } catch { }
    }
  }
  return , @($ips.Keys)
}

function Remove-NetRules {
  # A rule already gone is fine. Before, "The requested object could not be found" stopped
  # Apply-Net between removing the old rules and adding the new ones: the PC stayed open.
  Remove-NetFirewallRule -Group $RuleGroup -ErrorAction SilentlyContinue
}

function Apply-Net {
  $st = Get-State
  if ($st.net -ne 'off') { Remove-NetRules; return }
  $ranges = Get-BlockRanges (Resolve-Whitelist $st.whitelist)
  $ports = @('1-52', '54-65535')
  Remove-NetRules
  foreach ($proto in 'TCP', 'UDP') {
    New-NetFirewallRule -DisplayName "labctl: internet off ($proto)" -Group $RuleGroup -Direction Outbound `
      -Action Block -Protocol $proto -RemoteAddress $ranges -RemotePort $ports -Profile Any | Out-Null
  }
}

# Runs $Body with the internet open (installs and updates need it). The refresh task
# restores the block within 15 minutes if this process is killed before "finally".
function Invoke-WithInternet([scriptblock]$Body) {
  # Firewall changes take the state mutex, like "net" and "whitelist": a program install in
  # refresh and a panel command must not remove and add the rules at the same time.
  $off = Use-StateMutex { if ((Get-State).net -eq 'off') { Remove-NetRules; $true } else { $false } }
  if ($off) { Write-Host 'Internet is open on this PC until this step ends.' }
  try { & $Body } finally { if ($off) { Use-StateMutex { Apply-Net } } }
}

# Runs $Body holding the state mutex. Windows mutexes are re-entrant per thread, so this
# also works inside a command that already holds it.
function Use-StateMutex([scriptblock]$Body) {
  $m = New-StateMutex
  $held = $false
  try { $held = $m.WaitOne(120000) } catch [Threading.AbandonedMutexException] { $held = $true }
  try { & $Body } finally { if ($held) { $m.ReleaseMutex() }; $m.Dispose() }
}

# ---------- install lock (Software Restriction Policies) ----------
# Programs cannot start from the student's profile folder (Downloads, Desktop, TEMP).
# Store app installs by non-admins are blocked too.
# LNK is left out of the file types, otherwise desktop shortcuts stop working.

$LockRuleGuid = '{6f1d2a3b-0c4e-4b5a-9d7e-1a2b3c4d5e01}'
$RobloxRuleGuid = '{6f1d2a3b-0c4e-4b5a-9d7e-1a2b3c4d5e02}'
$RobloxTempRuleGuid = '{6f1d2a3b-0c4e-4b5a-9d7e-1a2b3c4d5e03}'
# Windows' default list of executable file types, without LNK.
$ExecTypes = @('ADE', 'ADP', 'BAS', 'BAT', 'CHM', 'CMD', 'COM', 'CPL', 'CRT', 'EXE', 'HLP', 'HTA', 'INF', 'INS', 'ISP',
  'MDB', 'MDE', 'MSC', 'MSI', 'MSP', 'MST', 'OCX', 'PCD', 'PIF', 'REG', 'SCR', 'SHS', 'URL', 'VB', 'WSC')

# Creates a registry key if it is missing. Never New-Item -Force on an existing key: it wipes its values.
function New-RegKey([string]$path) {
  if (-not (Test-Path $path)) { New-Item -Path $path -Force | Out-Null }
}

function Apply-Lock([switch]$Notify) {
  $st = Get-State
  # Always start from a clean key: a half-written policy could lock out the agent itself.
  cmd.exe /c 'reg.exe delete HKLM\SOFTWARE\Policies\Microsoft\Windows\Safer /f >nul 2>&1' | Out-Null
  if ($st.lock -eq 'on') {
    # Only the student's profile folder (Downloads, Desktop, AppData, TEMP). Administrators,
    # SYSTEM and the agent never fall under the rule, so PowerShell stays in full mode for them.
    $home_ = Get-StudentProfilePath
    if (-not $home_) { $home_ = "C:\Users\$Student" }
    New-RegKey $Safer
    Set-ItemProperty $Safer -Name PolicyScope -Value 1 -Type DWord        # first: never applies to administrators
    Set-ItemProperty $Safer -Name DefaultLevel -Value 0x40000 -Type DWord
    Set-ItemProperty $Safer -Name TransparentEnabled -Value 1 -Type DWord
    Set-ItemProperty $Safer -Name AuthenticodeEnabled -Value 0 -Type DWord
    Set-ItemProperty $Safer -Name ExecutableTypes -Value $ExecTypes -Type MultiString
    $k = "$Safer\0\Paths\$LockRuleGuid"
    New-RegKey $k
    Set-ItemProperty $k -Name SaferFlags -Value 0 -Type DWord
    Set-ItemProperty $k -Name Description -Value 'labctl install lock' -Type String
    Set-ItemProperty $k -Name ItemData -Value $home_ -Type ExpandString   # last: the rule is complete only now
    # Exception: Roblox Studio installs only per user, into AppData\Local\Roblox. A more specific
    # path rule wins, so this Unrestricted rule lets it run while the rest of the profile stays
    # blocked. Downside (accepted by the teacher, 25.11.2026): a program copied into this folder runs too.
    $kr = "$Safer\262144\Paths\$RobloxRuleGuid"
    New-RegKey $kr
    Set-ItemProperty $kr -Name SaferFlags -Value 0 -Type DWord
    Set-ItemProperty $kr -Name Description -Value 'labctl: Roblox Studio' -Type String
    Set-ItemProperty $kr -Name ItemData -Value "$home_\AppData\Local\Roblox" -Type ExpandString
    # Studio updates itself with RobloxStudioInstaller.exe from AppData\Local\Temp\Roblox
    # (blocked on pc-06, 2.12.2026). Same rule and the same accepted downside (2.12.2026).
    $kt = "$Safer\262144\Paths\$RobloxTempRuleGuid"
    New-RegKey $kt
    Set-ItemProperty $kt -Name SaferFlags -Value 0 -Type DWord
    Set-ItemProperty $kt -Name Description -Value 'labctl: Roblox Studio updates' -Type String
    Set-ItemProperty $kt -Name ItemData -Value "$home_\AppData\Local\Temp\Roblox" -Type ExpandString
    New-RegKey $AppxPolicy
    Set-ItemProperty $AppxPolicy -Name BlockNonAdminUserInstall -Value 1 -Type DWord
  } else {
    Remove-ItemProperty -Path $AppxPolicy -Name BlockNonAdminUserInstall -ErrorAction SilentlyContinue
  }
  # Tell running sessions that policy changed (not needed at boot).
  if ($Notify) { cmd.exe /c 'gpupdate /target:computer >nul 2>&1' | Out-Null }
}

# ---------- extra.ps1 ----------
# Newer features live in extra.ps1. A mistake there must never break status or updates,
# so every call is guarded.
$Extra = "$Dir\extra.ps1"

function New-StateMutex {
  # The SYSTEM task "refresh" usually creates this mutex first. With the default DACL that
  # shuts out labadmin over SSH ("Access to the path 'Global\labctl-state' is denied"):
  # give SYSTEM and Administrators full control, whoever creates it. Same as extra.ps1.
  $sec = New-Object Security.AccessControl.MutexSecurity
  foreach ($sid in 'S-1-5-18', 'S-1-5-32-544') {
    $id = New-Object Security.Principal.SecurityIdentifier $sid
    $sec.AddAccessRule((New-Object Security.AccessControl.MutexAccessRule($id, 'FullControl', 'Allow')))
  }
  $created = $false
  New-Object Threading.Mutex($false, 'Global\labctl-state', [ref]$created, $sec)
}

function Invoke-Extra([string]$cmd) {
  if (-not (Test-Path $Extra)) { return }
  try { & $Extra $cmd | Out-Host } catch { Write-Host "extra $($cmd): $($_.Exception.Message)" }
}

# ---------- student restrictions and anti-bypass ----------
# Re-applied at every boot and every 15 minutes, so nothing a student changes survives.
# Student-only settings go into the student's registry hive; teacher accounts created
# later are not restricted. Policy keys are read-only for the student.

function Set-Reg([string]$key, [string]$name, $value, [string]$type = 'REG_DWORD') {
  & reg.exe add $key /v $name /t $type /d $value /f | Out-Null
}

function Invoke-StudentHive([scriptblock]$body) {
  $u = Get-LocalUser -Name $Student -ErrorAction SilentlyContinue
  if (-not $u) { return }
  $sid = $u.SID.Value
  if (Test-Path "Registry::HKEY_USERS\$sid") { & $body "HKU\$sid"; return }   # signed in now
  $path = Get-StudentProfilePath
  if (-not $path -or -not (Test-Path "$path\NTUSER.DAT")) { return }          # no profile yet: next run
  cmd.exe /c "reg.exe load HKU\LabStudent `"$path\NTUSER.DAT`" >nul 2>&1" | Out-Null
  if ($LASTEXITCODE -ne 0) { return }
  try { & $body 'HKU\LabStudent' } finally {
    [gc]::Collect(); Start-Sleep -Milliseconds 300
    & reg.exe unload 'HKU\LabStudent' | Out-Null
  }
}

function Apply-Restrictions {
  # Whole PC: no Microsoft-account sign-in or new accounts from the sign-in screen,
  # no "Switch user", no lock-screen changes, no recovery environment (Shift+Restart
  # would offer "Reset this PC" and a command prompt).
  $sys = 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System'
  Set-Reg $sys NoConnectedUser 3
  Set-Reg $sys HideFastUserSwitching 1
  Set-Reg 'HKLM\SOFTWARE\Policies\Microsoft\Windows\Personalization' NoChangingLockScreen 1
  Set-Reg 'HKLM\SOFTWARE\Policies\Microsoft\Windows\Personalization' NoLockScreenSlideshow 1
  cmd.exe /c 'reagentc /disable >nul 2>&1' | Out-Null

  Invoke-StudentHive {
    param($root)
    $exp = "$root\Software\Microsoft\Windows\CurrentVersion\Policies\Explorer"
    $usys = "$root\Software\Microsoft\Windows\CurrentVersion\Policies\System"
    # Settings and Control Panel closed: wallpaper, colors, themes, lock screen, accounts,
    # network, display, apps. Wi-Fi, sound and brightness in the taskbar corner stay.
    Set-Reg $exp NoControlPanel 1
    Set-Reg "$root\Software\Microsoft\Windows\CurrentVersion\Policies\ActiveDesktop" NoChangingWallPaper 1
    Set-Reg $exp NoThemesTab 1
    Set-Reg $usys NoDispCPL 1
    # Taskbar and Start stay as set up: no taskbar menu, no moving or resizing, no Start edits.
    Set-Reg $exp NoTrayContextMenu 1
    Set-Reg $exp LockTaskbar 1
    Set-Reg $exp NoSetTaskbar 1
    Set-Reg $exp NoChangeStartMenu 1
    # No second desktops (Win+Ctrl+D, Win+Tab) and no Windows-key shortcuts at all.
    Set-Reg $exp NoWinKeys 1
    Set-Reg "$root\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" ShowTaskViewButton 0
    # No way to drop off the network: no Wi-Fi/airplane toggles in the Action Center,
    # no network icon to disconnect. Firewall rules apply on every network anyway.
    Set-Reg "$root\Software\Policies\Microsoft\Windows\Explorer" DisableNotificationCenter 1
    Set-Reg $exp HideSCANetwork 1
    # No Registry Editor.
    Set-Reg $usys DisableRegistryTools 1
  }
  # Student access switches from the panel (Settings, Terminal, Task Manager...) override the above.
  Invoke-Extra 'restrict-apply'
}

# ---------- keep the panel's way in open ----------

# After the Windows OpenSSH is replaced, its files disappear at the next restart. If the
# service still points there, sshd fails ("BN_init" entry point): point it at the GitHub build.
function Repair-SshdPath {
  $msiSshd = "$env:ProgramFiles\OpenSSH\sshd.exe"
  $svc = Get-CimInstance Win32_Service -Filter "Name='sshd'"
  if (-not $svc -or -not (Test-Path $msiSshd)) { return }
  if ($svc.PathName -notlike "*$env:ProgramFiles\OpenSSH\sshd.exe*") {
    # Same as "sc config sshd binPath=", without cmd.exe quoting problems; used at the next start.
    Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Services\sshd' -Name ImagePath -Value "`"$msiSshd`"" -Type ExpandString
    Write-Host "sshd service now runs $msiSshd"
  }
}

# The panel reaches this PC only through sshd: keep it automatic and running, and let
# Windows restart it if it ever stops.
function Ensure-Sshd {
  if (-not (Get-Service sshd -ErrorAction SilentlyContinue)) { return }
  Repair-SshdPath
  try { Set-Service sshd -StartupType Automatic } catch { }
  cmd.exe /c 'sc.exe failure sshd reset= 86400 actions= restart/5000/restart/10000/restart/30000 >nul 2>&1' | Out-Null
  for ($i = 0; $i -lt 3 -and (Get-Service sshd).Status -ne 'Running'; $i++) {
    try { Start-Service sshd } catch { Start-Sleep -Seconds 10 }
  }
  if ((Get-Service sshd).Status -ne 'Running') { Invoke-WithInternet { Reinstall-OpenSsh } }
}

# Last resort when sshd will not start: clean reinstall of the GitHub OpenSSH. The panel's
# key and the sshd configuration are kept. At most once every 6 hours.
function Reinstall-OpenSsh {
  $mark = "$Dir\ssh-reinstall.txt"
  if ((Test-Path $mark) -and ((Get-Date) - (Get-Item $mark).LastWriteTime).TotalHours -lt 6) { return }
  Set-Content $mark (Get-Date).ToString('s') -Encoding ASCII
  Write-Host 'sshd does not start: reinstalling OpenSSH'
  $ssh = "$env:ProgramData\ssh"
  $keep = "$Dir\ssh-keep"
  New-Item -ItemType Directory -Force $keep | Out-Null
  foreach ($f in 'administrators_authorized_keys', 'sshd_config') {
    if (Test-Path "$ssh\$f") { Copy-Item "$ssh\$f" "$keep\$f" -Force }
  }
  Stop-Service sshd -Force -ErrorAction SilentlyContinue
  foreach ($e in @(Get-UninstallKeys | ForEach-Object { Get-UninstallEntry $_ } | Where-Object { $_ -and $_.display -match '^OpenSSH' })) {
    if ($e.cmd -match '\{[0-9A-Fa-f-]+\}') { Start-Process msiexec.exe -ArgumentList "/x $($Matches[0]) /qn /norestart" -Wait -WindowStyle Hidden }
  }
  if (Get-Service sshd -ErrorAction SilentlyContinue) { & sc.exe delete sshd | Out-Null; Start-Sleep -Seconds 3 }
  Remove-Item "$ssh\ssh_host_*" -Force -ErrorAction SilentlyContinue   # new host keys; the panel accepts them
  $rel = Invoke-RestMethod -UseBasicParsing -Uri 'https://api.github.com/repos/PowerShell/Win32-OpenSSH/releases/latest' -TimeoutSec 60
  $asset = $rel.assets | Where-Object { $_.name -match '^OpenSSH-Win64-v[\d.]+\.msi$' } | Select-Object -First 1
  $msi = Join-Path $TmpDir $asset.name
  Invoke-WebRequest -UseBasicParsing -Uri $asset.browser_download_url -OutFile $msi -TimeoutSec 600
  Start-Process msiexec.exe -ArgumentList "/i `"$msi`" /qn ADDLOCAL=Server" -Wait -WindowStyle Hidden
  Remove-Item $msi -Force -ErrorAction SilentlyContinue
  New-Item -ItemType Directory -Force $ssh | Out-Null
  foreach ($f in 'administrators_authorized_keys', 'sshd_config') {
    if (Test-Path "$keep\$f") { Copy-Item "$keep\$f" "$ssh\$f" -Force }
  }
  & icacls.exe "$ssh\administrators_authorized_keys" /inheritance:r /grant:r '*S-1-5-32-544:F' '*S-1-5-18:F' /Q | Out-Null
  Repair-SshdPath
  Set-Service sshd -StartupType Automatic
  Start-Service sshd
  New-Item -ItemType File -Force "$Dir\fresh" | Out-Null   # tell the panel at registration: new host key
  Write-Host 'OpenSSH reinstalled'
}

# Pull update: when the panel has a newer agent, take it, even if the panel cannot
# reach this PC over SSH.
function Update-FromPanel {
  if (-not $Conf.server) { return }
  try { $build = (Invoke-WebRequest -UseBasicParsing -Uri ($Conf.server + '/agent/build?t=' + $Conf.token) -TimeoutSec 10).Content.Trim() } catch { return }
  $mine = if (Test-Path "$Dir\build.txt") { (Get-Content "$Dir\build.txt" -Raw).Trim() } else { '' }
  if ($build -and $build -ne $mine) { Write-Host "agent $mine -> $build"; Cmd-SelfUpdate }
}

# ---------- live screen ----------
# The student's session sends screen pictures straight to the panel (user-task.ps1 stream).
# It authenticates with a per-PC key, not with the enrollment token: the key file must be
# readable in the student's session and is worth nothing on any other PC.

function Get-ScreenKey {
  $f = "$Dir\screen.key"
  if (-not (Test-Path $f)) {
    $b = New-Object byte[] 24
    [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($b)
    Set-Content $f (-join ($b | ForEach-Object { '{0:x2}' -f $_ })) -Encoding ASCII
  }
  return (Get-Content $f -Raw).Trim()
}

function Start-ScreenStream {
  if (-not $Conf.server) { return }
  $cfg = @{ server = $Conf.server; name = $env:COMPUTERNAME.ToLower(); key = Get-ScreenKey } | ConvertTo-Json
  $f = "$UserDir\screen.json"
  if (-not (Test-Path $f) -or (Get-Content $f -Raw) -ne $cfg) { [IO.File]::WriteAllText($f, $cfg, [Text.Encoding]::ASCII) }
  # The task ignores a start while it already runs; the script also allows one per session.
  if (Get-ConsoleUser) { try { Start-ScheduledTask -TaskName 'labctl-user-stream' -ErrorAction Stop } catch { } }
}

# ---------- server communication ----------

function Fetch([string]$path, [string]$dest) {
  if (-not $Conf.server) { Die "server not set in $ConfFile" }
  for ($i = 1; ; $i++) {
    try { Invoke-WebRequest -UseBasicParsing -Uri ($Conf.server + $path + '?t=' + $Conf.token) -OutFile $dest -TimeoutSec 600; return }
    catch { if ($i -ge 5) { throw }; Start-Sleep -Seconds 10 }
  }
}

function Register-WithPanel {
  if (-not $Conf.server) { return }
  $cfg = Get-NetIPConfiguration | Where-Object { $_.IPv4DefaultGateway -and $_.NetAdapter.Status -eq 'Up' } | Select-Object -First 1
  if (-not $cfg) { return }
  $ip = ($cfg.IPv4Address | Select-Object -First 1).IPAddress
  $mac = ([string]$cfg.NetAdapter.MacAddress -replace '-', ':').ToLower()
  $fresh = Test-Path "$Dir\fresh"   # set by bootstrap: new SSH host key
  $body = @{ token = $Conf.token; name = $env:COMPUTERNAME.ToLower(); ip = $ip; mac = $mac; fresh = $fresh
            screen_key = Get-ScreenKey } | ConvertTo-Json -Compress
  try {
    Invoke-RestMethod -UseBasicParsing -Method Post -Uri ($Conf.server + '/api/register') -ContentType 'application/json' `
      -Body $body -TimeoutSec 5 | Out-Null
    if ($fresh) { Remove-Item "$Dir\fresh" -Force }
  } catch { }
}

# Runs "labctl <sub>" as SYSTEM through a scheduled task and streams its log. Windows
# Update refuses to install from an SSH (network) logon, so updates go this way.
function Invoke-AsSystem([string]$sub, [int]$minutes, [string]$extra = '') {
  # Own task name and log per call, so two calls never collide.
  $id = [guid]::NewGuid().ToString('N').Substring(0, 8)
  $task = "labctl-$sub-$id"
  $log = "$TmpDir\$sub-$id.log"
  $system = (New-Object Security.Principal.SecurityIdentifier 'S-1-5-18').Translate([Security.Principal.NTAccount]).Value
  $action = New-ScheduledTaskAction -Execute 'cmd.exe' `
    -Argument "/v:on /s /c `"call `"$Dir\labctl.cmd`" $sub $extra > `"$log`" 2>&1 & echo EXIT !ERRORLEVEL! >> `"$log`"`""
  $principal = New-ScheduledTaskPrincipal -UserId $system -LogonType ServiceAccount -RunLevel Highest
  $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes $minutes)
  Register-ScheduledTask -TaskName $task -Action $action -Principal $principal -Settings $settings -Force | Out-Null
  Start-ScheduledTask -TaskName $task
  $seen = 0; $code = 1
  do {
    Start-Sleep -Seconds 2
    $state = (Get-ScheduledTask -TaskName $task).State
    $lines = @()
    if (Test-Path $log) { try { $lines = @(Get-Content $log) } catch { } }
    for (; $seen -lt $lines.Count; $seen++) {
      if ($lines[$seen] -match '^EXIT (\d+)\s*$') { $code = [int]$Matches[1] } else { Write-Host $lines[$seen] }
    }
  } while ($state -eq 'Running')
  Unregister-ScheduledTask -TaskName $task -Confirm:$false
  Remove-Item $log -Force -ErrorAction SilentlyContinue
  if ($code -ne 0) { exit $code }
}

# ---------- commands ----------

function Cmd-Status {
  $st = Get-State
  $os = Get-CimInstance Win32_OperatingSystem
  $disk = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$env:SystemDrive'"
  $cpu = (Get-CimInstance Win32_Processor | Measure-Object LoadPercentage -Average).Average
  $out = [ordered]@{
    name      = $env:COMPUTERNAME.ToLower()
    user      = Get-ConsoleUser
    net       = $st.net
    lock      = $st.lock
    uptime    = [int]((Get-Date) - $os.LastBootUpTime).TotalSeconds
    load      = [math]::Round(([double]$cpu / 100) * [Environment]::ProcessorCount, 2)
    mem       = [int](100 - 100 * $os.FreePhysicalMemory / $os.TotalVisibleMemorySize)
    disk      = [int](100 - 100 * $disk.FreeSpace / $disk.Size)
    agent     = $AgentVersion
    build     = $(if (Test-Path "$Dir\build.txt") { (Get-Content "$Dir\build.txt" -Raw).Trim() } else { '' })
    whitelist = ($st.whitelist -join ' ')
    restrict  = (Read-Json "$Dir\restrict.json")
  }
  ConvertTo-AsciiJson $out
}

function Cmd-Msg([string]$b64) {
  $text = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($b64)).Trim()
  if (-not $text) { Die 'empty message' }
  if ($text.Length -gt 250) { $text = $text.Substring(0, 250) }   # msg.exe limit
  $exe = "$env:SystemRoot\System32\msg.exe"
  if (-not (Test-Path $exe)) { Die 'msg.exe not found (Windows 10 Home has no msg.exe)' }
  $n = @(Get-Sessions).Count
  & $exe '*' '/TIME:600' $text
  Write-Host "sent to $n session(s)"
}

function Cmd-Screenshot {
  # One screenshot at a time on this PC: parallel requests wait instead of
  # deleting each other's file.
  $mutex = New-Object Threading.Mutex($false, 'Global\labctl-shot')
  try { [void]$mutex.WaitOne(30000) } catch [Threading.AbandonedMutexException] { }
  try { Get-Screenshot } finally { $mutex.ReleaseMutex(); $mutex.Dispose() }
}

function Get-Screenshot {
  $file = "$UserDir\out\shot.png"
  Remove-Item $file -Force -ErrorAction SilentlyContinue
  if (-not (Get-ConsoleUser)) { Die 'no graphical session' }
  Start-ScheduledTask -TaskName 'labctl-user-shot'
  for ($i = 0; $i -lt 100 -and -not (Test-Path $file); $i++) { Start-Sleep -Milliseconds 250 }   # up to 25 s on a busy PC
  if (-not (Test-Path $file)) { Die 'screenshot failed' }
  Start-Sleep -Milliseconds 100
  [Convert]::ToBase64String([IO.File]::ReadAllBytes($file))
  Remove-Item $file -Force -ErrorAction SilentlyContinue
}

function Cmd-Logout {
  $s = @(Get-Sessions | Where-Object { $_.User -eq $Student })
  foreach ($x in $s) { & logoff.exe $x.Id }
  Write-Host "logged out $Student"
}

function Invoke-Robocopy([string]$from, [string]$to) {
  & robocopy.exe $from $to /MIR /XJ /R:1 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
  if ($LASTEXITCODE -ge 8) { Die "robocopy failed ($LASTEXITCODE): $from" }
}

function Cmd-Snapshot { # save the current student folders as the clean template
  $home_ = Get-StudentProfilePath
  if (-not $home_) { Die "no profile for $Student yet; sign in as $Student once" }
  New-Item -ItemType Directory -Force $Template | Out-Null
  foreach ($f in $ProfileFolders) {
    $src = Join-Path $home_ $f; $dst = Join-Path $Template $f
    if (Test-Path $src) { Invoke-Robocopy $src $dst }
    elseif (Test-Path $dst) { Remove-Item $dst -Recurse -Force }
  }
  $mb = [math]::Round(((Get-ChildItem $Template -Recurse -File -Force -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum) / 1MB, 1)
  Write-Host "template saved ($mb MB)"
}

function Cmd-Reset { # restore student folders from the template (deletes student files)
  if (-not (Test-Path $Template)) { Die 'no template; run snapshot first' }
  $home_ = Get-StudentProfilePath
  if (-not $home_) { Die "no profile for $Student" }
  Cmd-Logout
  for ($i = 0; $i -lt 20 -and @(Get-Sessions | Where-Object { $_.User -eq $Student }).Count; $i++) { Start-Sleep -Seconds 1 }
  Start-Sleep -Seconds 3   # let Windows unload the profile
  foreach ($f in $ProfileFolders) {
    $src = Join-Path $Template $f; $dst = Join-Path $home_ $f
    if (Test-Path $src) { Invoke-Robocopy $src $dst }
    elseif (Test-Path $dst) { Get-ChildItem $dst -Force | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue }
  }
  Write-Host 'profile reset; the student signs in again automatically after a restart'
}

# ---------- programs added in the panel (Setup > Programs) ----------
# The panel keeps a catalog. Programs are installed only when the teacher presses Send:
# "sync-apps retry <id>" installs that one program, "sync-apps retry" every missing one.
# Removed programs are uninstalled at once and by the refresh task every 15 minutes
# ("sync-apps removals"), so computers that were off catch up; refresh never downloads.
# Installed entries are recorded in apps.json (id -> sha256).

$AppsState = "$Dir\apps.json"
$AppTimeoutMinutes = 20

$UninstallRoots = @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall',
  'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall')

function Get-UninstallKeys {
  foreach ($r in $UninstallRoots) { Get-ChildItem $r -ErrorAction SilentlyContinue | ForEach-Object { $_.PSPath } }
}

# Shared components that Windows updates in the background or that installers bring along.
# They appear next to a program installed in the same minute (Edge WebView2 next to
# VS Code on a fresh Windows), but removing that program must never remove them.
$SharedRuntimes = '^(Microsoft Edge|Microsoft Visual C\+\+ .*Redistributable|Microsoft \.NET|Microsoft Windows Desktop Runtime|Microsoft ASP\.NET|Microsoft Update Health Tools)'

function Get-UninstallEntry([string]$key) {
  $k = Get-ItemProperty $key -ErrorAction SilentlyContinue
  if (-not $k -or -not $k.UninstallString) { return $null }
  if ([string]$k.DisplayName -match $SharedRuntimes) { return $null }
  @{ key = $key; display = [string]$k.DisplayName; quiet = [string]$k.QuietUninstallString; cmd = [string]$k.UninstallString }
}

# Silent form of an uninstall command from the registry.
function Get-QuietUninstall($e) {
  if ($e.quiet) { return $e.quiet }
  $u = $e.cmd
  if ($u -match '(?i)msiexec(\.exe)?\s+/[ix]\s*(\{[0-9a-f-]+\})') { return "msiexec.exe /x $($Matches[2]) /qn /norestart" }
  if ($u -match '(?i)unins\d*\.exe') { return "$u /VERYSILENT /SUPPRESSMSGBOXES /NORESTART" }
  return "$u /S"   # NSIS and most other installers
}

function Wait-Installer($p, [string]$what) {
  # A program that waits for a click never ends in this hidden session: stop it.
  if (-not $p.WaitForExit($AppTimeoutMinutes * 60000)) {
    try { $p.Kill() } catch { }
    throw "$what gave no answer after $AppTimeoutMinutes min: the silent options are probably wrong"
  }
  if ($p.ExitCode -notin 0, 1641, 3010) { throw "$what exit code $($p.ExitCode)" }
}

# Installs one catalog entry. Returns what is needed to uninstall it later. Everything
# runs in the hidden service session: the student sees no window.
function Install-CatalogApp($app, [string]$file) {
  if ($app.kind -eq 'zip') {
    # Portable program: unpack to Program Files\LabApps\<name>, shortcut in Start and on the desktop.
    $safe = ($app.name -replace '[^A-Za-z0-9 ._-]', '').Trim()
    if (-not $safe) { $safe = $app.id }
    $dest = "$env:ProgramFiles\LabApps\$safe"
    if (Test-Path $dest) { Remove-Item $dest -Recurse -Force }
    New-Item -ItemType Directory -Force $dest | Out-Null
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [IO.Compression.ZipFile]::ExtractToDirectory($file, $dest)
    $exe = Get-ChildItem $dest -Recurse -Depth 3 -Filter *.exe |
      Where-Object { $_.Name -notmatch 'unins|uninstall|crash|update|setup' } | Select-Object -First 1
    if (-not $exe) { throw 'no .exe in the ZIP' }
    $shell = New-Object -ComObject WScript.Shell
    $links = @("$env:ProgramData\Microsoft\Windows\Start Menu\Programs\$safe.lnk", "$env:PUBLIC\Desktop\$safe.lnk")
    foreach ($lnk in $links) {
      $s = $shell.CreateShortcut($lnk); $s.TargetPath = $exe.FullName; $s.WorkingDirectory = $exe.DirectoryName; $s.Save()
    }
    return @{ zipdir = $dest; links = $links }
  }
  $before = @(Get-UninstallKeys)
  switch ($app.kind) {
    'msi' { $p = Start-Process msiexec.exe -ArgumentList ("/i `"$file`" " + $app.args) -WindowStyle Hidden -PassThru }
    'exe' { $p = Start-Process $file -ArgumentList $app.args -WindowStyle Hidden -PassThru }
    default { throw "unknown kind $($app.kind)" }
  }
  Wait-Installer $p 'installer'
  $added = @(Get-UninstallKeys | Where-Object { $before -notcontains $_ } | ForEach-Object { Get-UninstallEntry $_ } | Where-Object { $_ })
  return @{ uninstall = $added }
}

function Uninstall-CatalogApp($rec, [string]$name) {
  if ($rec -and $rec.zipdir) {
    Remove-Item $rec.zipdir -Recurse -Force -ErrorAction SilentlyContinue
    foreach ($l in @($rec.links)) { Remove-Item $l -Force -ErrorAction SilentlyContinue }
    return
  }
  # Older agents recorded shared components too: skip them here.
  $entries = @(if ($rec -and $rec.uninstall) { $rec.uninstall | Where-Object { [string]$_.display -notmatch $SharedRuntimes } })
  if (-not $entries.Count) {
    # Installed before uninstall data was recorded: find it by name.
    $needle = $name.ToLower()
    $entries = @(Get-UninstallKeys | ForEach-Object { Get-UninstallEntry $_ } |
      Where-Object { $_ -and $_.display -and $_.display.ToLower().Contains($needle) })
  }
  if (-not $entries.Count) { throw 'no uninstaller found' }
  foreach ($e in $entries) {
    $cmd = Get-QuietUninstall $e
    # NSIS uninstallers copy themselves to TEMP and return at once; "_?=<folder>" makes
    # them run in place and wait. The folder (with uninstall.exe) is deleted afterwards.
    $exe = if ($e.cmd -match '^\s*"([^"]+)"') { $Matches[1] } elseif ($e.cmd -match '^\s*(\S+\.exe)') { $Matches[1] } else { '' }
    $nsisDir = $null
    if ($exe -and $exe -notmatch '(?i)msiexec' -and (Test-Path $exe)) {
      $fs = [IO.File]::OpenRead($exe)
      try { $buf = New-Object byte[] ([math]::Min($fs.Length, 4MB)); [void]$fs.Read($buf, 0, $buf.Length) } finally { $fs.Dispose() }
      if ([Text.Encoding]::ASCII.GetString($buf).Contains('Nullsoft')) { $nsisDir = Split-Path $exe; $cmd += " _?=$nsisDir" }
    }
    $p = Start-Process cmd.exe -ArgumentList ('/s /c "' + $cmd + '"') -WindowStyle Hidden -PassThru
    Wait-Installer $p 'uninstaller'
    for ($i = 0; $i -lt 90 -and $e.key -and (Test-Path $e.key); $i++) { Start-Sleep -Seconds 2 }
    if ($e.key -and (Test-Path $e.key)) { throw "$($e.display) is still installed after its uninstaller ran" }
    if ($nsisDir -and (Test-Path $nsisDir)) { Remove-Item $nsisDir -Recurse -Force -ErrorAction SilentlyContinue }
  }
}

# Direct internet link for a program published on itch.io (free download). The signed
# link is valid for 60 seconds, so the download has to start right away.
function Get-ItchUrl([string]$page, [string]$upload) {
  $ua = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64)'
  $csrf = { param($html) [regex]::Match($html, 'csrf_token" (?:content|value)="([^"]+)"').Groups[1].Value }
  $p = Invoke-WebRequest -UseBasicParsing -Uri $page -SessionVariable web -UserAgent $ua -TimeoutSec 30
  $r = Invoke-RestMethod -UseBasicParsing -Method Post -Uri "$page/download_url" -WebSession $web -UserAgent $ua -Body @{ csrf_token = (& $csrf $p.Content) }
  $p2 = Invoke-WebRequest -UseBasicParsing -Uri $r.url -WebSession $web -UserAgent $ua -TimeoutSec 30
  $f = Invoke-RestMethod -UseBasicParsing -Method Post -WebSession $web -UserAgent $ua -Headers @{ 'X-Requested-With' = 'XMLHttpRequest' } `
    -Uri "$page/file/$($upload)?source=view_game&as_props=1&after_download_lightbox=true" -Body @{ csrf_token = (& $csrf $p2.Content) }
  if (-not $f.url) { throw 'itch.io gave no download link' }
  return [string]$f.url
}

# -Retry: also retry entries that failed 3 times. -Only: install just this catalog id.
# -RemovalsOnly: uninstall removed programs, install nothing.
# -Source: take the list and the files from another server with the panel's /apps.json and
# /apps/<id> (tools/rollout/seed.ps1 on a classroom PC while the Mac is away).
function Cmd-SyncApps([switch]$Retry, [string]$Only = '', [switch]$RemovalsOnly, [string]$Source = '') {
  $server = if ($Source) { $Source } else { $Conf.server }
  if (-not $server) { return }
  $mutex = New-Object Threading.Mutex($false, 'Global\labctl-apps')
  try { [void]$mutex.WaitOne(1800000) } catch [Threading.AbandonedMutexException] { }
  try {
    # ForEach-Object unrolls the list: Windows PowerShell 5.1 returns a JSON array as one object.
    $catalog = @(Invoke-RestMethod -UseBasicParsing -Uri ($server + '/apps.json?t=' + $Conf.token) -TimeoutSec 20 | ForEach-Object { $_ })
    $state = @{}
    $saved = Read-Json $AppsState
    if ($saved) { foreach ($p in $saved.PSObject.Properties) { $state[$p.Name] = $p.Value } }

    # Programs removed in the panel: uninstall them here.
    foreach ($app in @($catalog | Where-Object { $_.removed -and $state.ContainsKey($_.id) })) {
      Write-Host "==> remove $($app.name)"
      try {
        if ($state[$app.id].ok) { Uninstall-CatalogApp $state[$app.id] $app.name }
        $state.Remove($app.id)
        Write-Host '    removed'
      } catch {
        Write-Host "    FAILED: $($_.Exception.Message)"
        $state.Remove($app.id)   # do not retry forever; the program stays
        $script:SyncFailed = $true
      } finally { Write-Json $AppsState $state }
    }

    $wanted = @($catalog | Where-Object { -not $_.removed -and (-not $Only -or $_.id -eq $Only) })
    $todo = @($wanted | Where-Object {
      $s = $state[$_.id]
      -not ($s -and $s.sha256 -eq $_.sha256 -and ($s.ok -or (-not $Retry -and $s.tries -ge 3)))
    })
    if ($RemovalsOnly) { }
    elseif (-not $todo.Count) { Write-Host "programs: all $($wanted.Count) installed" }
    else {
      Invoke-WithInternet {   # web installers download parts from the internet
        foreach ($app in $todo) {
          $s = $state[$app.id]
          $tries = if ($s -and $s.sha256 -eq $app.sha256) { [int]$s.tries } else { 0 }
          Write-Host "==> $($app.name)"
          $file = Join-Path $TmpDir ($app.id + '.' + $app.kind)
          try {
            # Big programs come straight from the internet when they can: over Wi-Fi a copy from
            # the Mac crosses the access point twice and all PCs share that one radio.
            $got = $false
            if ($app.web_url) {
              try {
                Invoke-WebRequest -UseBasicParsing -Uri $app.web_url -OutFile $file -TimeoutSec 7200
                $got = $true; Write-Host '    downloaded from the internet'
              } catch { Write-Host "    internet download failed ($($_.Exception.Message)), using the panel" }
            }
            if (-not $got -and $app.itch_page) {
              try {
                Invoke-WebRequest -UseBasicParsing -Uri (Get-ItchUrl $app.itch_page $app.itch_upload) -OutFile $file -TimeoutSec 7200
                $got = $true; Write-Host '    downloaded from the internet'
              } catch { Write-Host "    internet download failed ($($_.Exception.Message)), using the panel" }
            }
            if ($got -and (Get-FileHash $file -Algorithm SHA256).Hash -ne $app.sha256.ToUpper()) {
              Write-Host '    the internet file differs from the panel copy, using the panel'; $got = $false
            }
            if (-not $got) { Invoke-WebRequest -UseBasicParsing -Uri ($server + $app.url + '?t=' + $Conf.token) -OutFile $file -TimeoutSec 7200 }
            if ((Get-FileHash $file -Algorithm SHA256).Hash -ne $app.sha256.ToUpper()) { throw 'download damaged (checksum)' }
            $rec = Install-CatalogApp $app $file
            $rec.sha256 = $app.sha256; $rec.ok = $true; $rec.tries = $tries + 1
            $state[$app.id] = $rec
            Write-Host '    installed'
          } catch {
            $state[$app.id] = @{ sha256 = $app.sha256; ok = $false; tries = $tries + 1 }
            Write-Host "    FAILED (try $($tries + 1) of 3): $($_.Exception.Message)"
            $script:SyncFailed = $true
          } finally {
            Remove-Item $file -Force -ErrorAction SilentlyContinue
            Write-Json $AppsState $state
          }
        }
      }
    }
  } finally { $mutex.ReleaseMutex(); $mutex.Dispose() }
  if ($script:SyncFailed) { exit 1 }
}

function Cmd-Update {
  Invoke-WithInternet { Invoke-AsSystem 'update-run' 120 }
}

# Called by Cmd-Update through the SYSTEM task; Invoke-AsSystem shows its output.
function Cmd-UpdateRun {
  function L([string]$t) { Write-Host $t }
  try {
    $session = New-Object -ComObject Microsoft.Update.Session
    L 'Searching for updates...'
    $found = $session.CreateUpdateSearcher().Search("IsInstalled=0 and IsHidden=0 and Type='Software'")
    if ($found.Updates.Count -eq 0) { L 'No updates.'; return }
    $list = New-Object -ComObject Microsoft.Update.UpdateColl
    foreach ($u in $found.Updates) {
      if (-not $u.EulaAccepted) { $u.AcceptEula() }
      [void]$list.Add($u); L ('  ' + $u.Title)
    }
    L "Downloading $($list.Count) update(s)..."
    $dl = $session.CreateUpdateDownloader(); $dl.Updates = $list; [void]$dl.Download()
    L 'Installing...'
    $inst = $session.CreateUpdateInstaller(); $inst.Updates = $list
    $res = $inst.Install()
    L ('Result code {0} (2 = done, 3 = done with errors). Restart needed: {1}' -f $res.ResultCode, $res.RebootRequired)
    if ($res.ResultCode -eq 2 -or $res.ResultCode -eq 3) { L 'system updated' } else { exit 1 }
  } catch {
    L ('Error: ' + $_.Exception.Message); exit 1
  }
}

function Cmd-SelfUpdate {
  if (-not $Conf.server) { Die "server not set in $ConfFile" }
  $text = (Invoke-WebRequest -UseBasicParsing -Uri ($Conf.server + '/bootstrap.ps1?t=' + $Conf.token) -TimeoutSec 120).Content
  & ([scriptblock]::Create($text)) update
}

# Commands that change PC state run one at a time: two at once (for example "lock on"
# and "lock off") could leave a half-written policy behind.
if ($Command -in 'net', 'whitelist', 'lock', 'apply', 'refresh') {
  $StateMutex = New-StateMutex
  try { [void]$StateMutex.WaitOne(120000) } catch [Threading.AbandonedMutexException] { }
}

switch ($Command) {
  'status' { Cmd-Status }
  'net' {
    if ($Rest.Count -lt 1 -or $Rest[0] -notin 'on', 'off') { Die 'net on|off' }
    $st = Get-State; $st.net = $Rest[0]; Save-State $st; Apply-Net; Write-Host "net $($Rest[0])"
  }
  'whitelist' {
    $doms = @($Rest | ForEach-Object { $_ -split '[ ,]+' } | Where-Object { $_ -match '^[A-Za-z0-9.-]+$' })
    $st = Get-State; $st.whitelist = $doms; Save-State $st; Apply-Net
    Write-Host "whitelist: $($doms -join ' ')"
  }
  'lock' {
    if ($Rest.Count -lt 1 -or $Rest[0] -notin 'on', 'off') { Die 'lock on|off' }
    $st = Get-State; $st.lock = $Rest[0]; Save-State $st; Apply-Lock -Notify; Write-Host "lock $($Rest[0])"
  }
  'msg' { Cmd-Msg ($Rest -join '') }
  'screenshot' { Cmd-Screenshot }
  'logout' { Cmd-Logout }
  'snapshot' { Cmd-Snapshot }
  'reset' { Cmd-Reset }
  # From the panel (SSH): run as SYSTEM, outside the SSH session. Windows ends every
  # process of an SSH session when it closes, which kills self-copying uninstallers.
  'sync-apps' { Invoke-AsSystem 'sync-apps-run' 120 ($Rest -join ' ') }
  'sync-apps-run' {
    $id = [string](@($Rest | Where-Object { $_ -match '^[0-9a-f]{8}$' }) | Select-Object -First 1)
    $src = [string](@($Rest | Where-Object { $_ -match '^source=(https?://[A-Za-z0-9.:-]+)$' } | ForEach-Object { $_.Substring(7) }) | Select-Object -First 1)
    Cmd-SyncApps -Retry:($Rest -contains 'retry') -Only $id -RemovalsOnly:($Rest -contains 'removals') -Source $src
  }
  'update' { Cmd-Update }
  'optimize' { Invoke-AsSystem 'optimize-run' 120 }   # remove preinstalled apps again (new list after an update)
  'optimize-run' { & "$Dir\optimize.ps1" -Student $Student }
  'update-run' { Cmd-UpdateRun }
  'self-update' { Cmd-SelfUpdate }
  'reboot' { & shutdown.exe /r /t 5 /c 'Restart from the teacher panel'; Write-Host 'restarting' }
  'poweroff' { & shutdown.exe /s /t 5 /c 'Shutdown from the teacher panel'; Write-Host 'shutting down' }
  'apply' { Ensure-Sshd; Apply-Lock; Apply-Net; Apply-Restrictions; Start-ScreenStream; Invoke-Extra 'ensure'; Write-Host 'applied' }   # boot task, agent update
  'refresh' {    # every 15 min: re-resolve whitelist, report IP, catch up on removed programs
    Ensure-Sshd; Apply-Net; Register-WithPanel; Apply-Restrictions; Start-ScreenStream; Invoke-Extra 'ensure'
    try { $StateMutex.ReleaseMutex() } catch { }   # program installs may take long: do not hold up the panel's commands
    # All PCs run this at the same minute: spread the downloads so the Wi-Fi is not flooded.
    Start-Sleep -Seconds (Get-Random -Minimum 0 -Maximum 240)
    try { Update-FromPanel } catch { Write-Host "update: $($_.Exception.Message)" }
    try { Cmd-SyncApps -RemovalsOnly } catch { Write-Host "programs: $($_.Exception.Message)" }   # installs: only Send
    Write-Host 'refreshed'
  }
  'version' { $AgentVersion }
  default {
    if ($Command -and (Test-Path $Extra)) { & $Extra $Command @Rest; exit $LASTEXITCODE }
    Die 'usage: labctl status|net on|off|whitelist DOM...|lock on|off|msg BASE64|screenshot|logout|snapshot|reset|sync-apps|optimize|update|self-update|reboot|poweroff|apply|refresh' }
}
exit 0
