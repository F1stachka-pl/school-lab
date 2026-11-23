# bootstrap.ps1 - first-time setup of one classroom PC (Windows 10 version 1809 or later).
# Served by the admin panel with SERVER/TOKEN/PUBKEY filled in. Run in Windows PowerShell
# opened as Administrator:
#   & ([scriptblock]::Create((irm -UseBasicParsing "http://<mac>:8765/bootstrap.ps1?t=<token>"))) 07
#   ... ))) update      # refresh agent files only
# Uses "return", never "exit": exit would close the teacher's PowerShell window.
# ASCII only: Windows PowerShell 5.1 reads files without a BOM in the legacy code page.
param([string]$Arg = '')
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
try { Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass -Force } catch { }   # lets this window run optimize.ps1

$Server = '__SERVER__'
$Token = '__TOKEN__'
$PubKey = '__PUBKEY__'
$Build = '__BUILD__'   # agent build: the panel updates a PC whose build differs
$StudentUser = if ($env:STUDENT_USER) { $env:STUDENT_USER } else { 'student' }
$StudentPass = if ($env:STUDENT_PASS) { $env:STUDENT_PASS } else { 'student' }
$AdminUser = 'labadmin'
$Dir = 'C:\ProgramData\labctl'
$UserDir = 'C:\ProgramData\labctl-user'
$SshDir = 'C:\ProgramData\ssh'

function Step([string]$t) { Write-Host "==> $t" -ForegroundColor Cyan }

function Get-AccountName([string]$sid) {   # localized: "BUILTIN\Users" is "BUILTIN\Uzytkownicy" in Polish
  (New-Object Security.Principal.SecurityIdentifier $sid).Translate([Security.Principal.NTAccount]).Value
}

# Folder with only Administrators and SYSTEM, plus Users with $usersRight if given.
function Set-PrivateDir([string]$path, [string]$usersRight) {
  New-Item -ItemType Directory -Force $path | Out-Null
  $a = @($path, '/inheritance:r', '/grant:r', '*S-1-5-32-544:(OI)(CI)F', '*S-1-5-18:(OI)(CI)F')
  if ($usersRight) { $a += "*S-1-5-32-545:(OI)(CI)$usersRight" }
  & icacls.exe @a /Q | Out-Null
  if ($LASTEXITCODE -ne 0) { throw "icacls failed on $path" }
  # Existing files and folders inherit the new ACL. Never use /T with (OI)(CI) grants:
  # on files they do not apply, and /inheritance:r leaves the file with no access at all.
  if (Get-ChildItem $path -Force) { & icacls.exe "$path\*" /reset /T /Q | Out-Null }
}

function Write-Ascii([string]$path, [string]$text) {
  [IO.File]::WriteAllText($path, $text, [Text.Encoding]::ASCII)
}

# Retries: Wi-Fi drops for a moment, or the panel on the Mac restarts.
function Get-AgentFile([string]$name, [string]$dest) {
  for ($i = 1; ; $i++) {
    try { Invoke-WebRequest -UseBasicParsing -Uri "$Server/agent/$($name)?t=$Token" -OutFile $dest -TimeoutSec 120; return }
    catch {
      if ($i -ge 10) { throw "Cannot download $name from the panel ($Server): $($_.Exception.Message). Is Classroom Panel open on the Mac?" }
      Write-Host "  panel not reachable, retry $i of 9 in 10 s..." -ForegroundColor Yellow
      Start-Sleep -Seconds 10
    }
  }
}

function Install-Agent {
  Step 'labctl agent'
  Set-PrivateDir $Dir $null            # holds the enrollment token
  Set-PrivateDir $UserDir 'RX'
  Set-PrivateDir "$UserDir\out" 'M'    # screenshots written by the student session
  Get-AgentFile 'labctl.ps1' "$Dir\labctl.ps1"
  Get-AgentFile 'user-task.ps1' "$UserDir\user-task.ps1"
  Get-AgentFile 'optimize.ps1' "$Dir\optimize.ps1"
  Get-AgentFile 'extra.ps1' "$Dir\extra.ps1"
  Write-Ascii "$Dir\labctl.cmd" "@powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -File `"%~dp0labctl.ps1`" %*`r`n@exit /b %ERRORLEVEL%`r`n"
  Write-Ascii "$UserDir\shot.vbs" ("CreateObject(""WScript.Shell"").Run ""powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File """"$UserDir\user-task.ps1"""""", 0, True`r`n")
  Write-Ascii "$UserDir\stream.vbs" ("CreateObject(""WScript.Shell"").Run ""powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File """"$UserDir\user-task.ps1"""" stream"", 0, True`r`n")
  Write-Ascii "$Dir\config.json" (@{ server = $Server; token = $Token; student = $StudentUser } | ConvertTo-Json)
  Write-Ascii "$Dir\build.txt" $Build

  $system = Get-AccountName 'S-1-5-18'
  $sys = New-ScheduledTaskPrincipal -UserId $system -LogonType ServiceAccount -RunLevel Highest
  $settings = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable `
    -ExecutionTimeLimit (New-TimeSpan -Hours 2) -MultipleInstances IgnoreNew   # refresh may install programs
  Register-ScheduledTask -TaskName 'labctl-boot' -Principal $sys -Settings $settings -Force `
    -Action (New-ScheduledTaskAction -Execute "$Dir\labctl.cmd" -Argument 'apply') `
    -Trigger (New-ScheduledTaskTrigger -AtStartup) | Out-Null
  $atBoot = New-ScheduledTaskTrigger -AtStartup
  $atBoot.Delay = 'PT1M'
  $every15 = New-ScheduledTaskTrigger -Once -At (Get-Date).Date -RepetitionInterval (New-TimeSpan -Minutes 15)
  Register-ScheduledTask -TaskName 'labctl-refresh' -Principal $sys -Settings $settings -Force `
    -Action (New-ScheduledTaskAction -Execute "$Dir\labctl.cmd" -Argument 'refresh') `
    -Trigger @($atBoot, $every15) | Out-Null
  # Runs in the session of whoever is signed in (members of Users), for screenshots.
  $users = New-ScheduledTaskPrincipal -GroupId (Get-AccountName 'S-1-5-32-545') -RunLevel Limited
  $short = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -ExecutionTimeLimit (New-TimeSpan -Minutes 1) -MultipleInstances IgnoreNew
  Register-ScheduledTask -TaskName 'labctl-user-shot' -Principal $users -Settings $short -Force `
    -Action (New-ScheduledTaskAction -Execute 'wscript.exe' -Argument "//B //Nologo `"$UserDir\shot.vbs`"") | Out-Null   # //B: never an error box for the student
  # Live screen: starts at every sign-in and runs for the whole session, hidden.
  $endless = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries `
    -ExecutionTimeLimit ([TimeSpan]::Zero) -MultipleInstances IgnoreNew
  Register-ScheduledTask -TaskName 'labctl-user-stream' -Principal $users -Settings $endless -Force `
    -Trigger (New-ScheduledTaskTrigger -AtLogOn) `
    -Action (New-ScheduledTaskAction -Execute 'wscript.exe' -Argument "//B //Nologo `"$UserDir\stream.vbs`"") | Out-Null
}

function Install-OpenSshMsi {
  Write-Host 'Installing OpenSSH from github.com/PowerShell/Win32-OpenSSH'
  $rel = Invoke-RestMethod -UseBasicParsing -Uri 'https://api.github.com/repos/PowerShell/Win32-OpenSSH/releases/latest'
  $asset = $rel.assets | Where-Object { $_.name -match '^OpenSSH-Win64-v[\d.]+\.msi$' } | Select-Object -First 1
  if (-not $asset) { throw 'OpenSSH MSI not found' }
  $msi = Join-Path $env:TEMP $asset.name
  Invoke-WebRequest -UseBasicParsing -Uri $asset.browser_download_url -OutFile $msi
  $p = Start-Process msiexec.exe -ArgumentList "/i `"$msi`" /qn ADDLOCAL=Server" -Wait -PassThru
  if ($p.ExitCode -notin 0, 3010) { throw "OpenSSH MSI exited with code $($p.ExitCode)" }
}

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

# Starts sshd. On failure prints what sshd itself reports, so the cause is on screen.
function Start-Sshd {
  try { Start-Service sshd; return $true } catch { }
  Write-Host 'sshd did not start. What sshd reports:' -ForegroundColor Yellow
  $svc = Get-CimInstance Win32_Service -Filter "Name='sshd'"
  $exe = if ($svc) { ($svc.PathName -replace '^"([^"]+)".*$', '$1') } else { '' }
  if ($exe -and (Test-Path $exe)) {
    cmd.exe /c "`"$exe`" -t 2>&1" | ForEach-Object { Write-Host "  $_" }
  } else {
    Write-Host "  sshd.exe not found ($exe)"
  }
  return $false
}


# MSI OpenSSH registered in Windows but with its service gone: "msiexec /i" would do nothing.
function Remove-OpenSshMsi {
  foreach ($r in 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall') {
    foreach ($k in @(Get-ChildItem $r -ErrorAction SilentlyContinue | ForEach-Object { Get-ItemProperty $_.PSPath } | Where-Object { $_.DisplayName -match '^OpenSSH' })) {
      if ($k.UninstallString -match '\{[0-9A-Fa-f-]+\}') {
        Write-Host "Removing $($k.DisplayName)"
        Start-Process msiexec.exe -ArgumentList "/x $($Matches[0]) /qn /norestart" -Wait
      }
    }
  }
}

# The panel's way in: key-only sshd configuration, the panel's key, the firewall rule.
function Set-PanelAccess {
  $cfgFile = "$SshDir\sshd_config"
  $cfg = Get-Content $cfgFile -Raw
  if ($cfg -notmatch '# labctl') {
    # Key login only. Match User works on every Windows language ("administrators" is localized).
    $cfg = "# labctl`r`nPasswordAuthentication no`r`nPubkeyAuthentication yes`r`n`r`n" + $cfg.TrimEnd() +
      "`r`n`r`n# labctl`r`nMatch User $AdminUser`r`n       AuthorizedKeysFile __PROGRAMDATA__/ssh/administrators_authorized_keys`r`n"
    Write-Ascii $cfgFile $cfg
  }
  $keys = "$SshDir\administrators_authorized_keys"
  Write-Ascii $keys "$PubKey`n"
  & icacls.exe $keys /inheritance:r /grant:r '*S-1-5-32-544:F' '*S-1-5-18:F' /Q | Out-Null
  Stop-Service sshd -Force -ErrorAction SilentlyContinue
  if (-not (Start-Sshd)) { throw 'OpenSSH Server does not start after the configuration change.' }
  Get-NetFirewallRule -Name 'labctl-ssh' -ErrorAction SilentlyContinue | Remove-NetFirewallRule
  New-NetFirewallRule -Name 'labctl-ssh' -DisplayName 'labctl: SSH from the local network' -Direction Inbound `
    -Protocol TCP -LocalPort 22 -RemoteAddress @('10.0.0.0/8', '172.16.0.0/12', '192.168.0.0/16') -Action Allow -Profile Any | Out-Null
  Disable-NetFirewallRule -Name 'OpenSSH-Server-In-TCP' -ErrorAction SilentlyContinue   # Windows' own rule allows any address
}

$me = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
if (-not $me.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
  Write-Host 'Open PowerShell as Administrator (right-click Start > Windows PowerShell (Admin)) and run the command again.' -ForegroundColor Red
  return
}

if ($Arg -eq 'update') {
  $old = Get-Content "$Dir\config.json" -Raw -ErrorAction SilentlyContinue | ConvertFrom-Json
  if ($old -and $old.student) { $StudentUser = $old.student }
  $optBefore = if (Test-Path "$Dir\optimize.ps1") { (Get-FileHash "$Dir\optimize.ps1").Hash } else { '' }
  if (-not (Get-Service sshd -ErrorAction SilentlyContinue)) {
    Step 'OpenSSH Server is missing: installing it again'
    Remove-OpenSshMsi
    Install-OpenSshMsi
    Repair-SshdPath
    Set-Service sshd -StartupType Automatic
    [void](Start-Sshd)
    Set-PanelAccess
    New-Item -ItemType File -Force "$Dir\fresh" | Out-Null   # new host key: tell the panel
  }
  Install-Agent
  & "$Dir\labctl.cmd" apply
  if ((Get-FileHash "$Dir\optimize.ps1").Hash -ne $optBefore) {
    Write-Host 'Cleanup list changed: removing apps again'
    & "$Dir\labctl.cmd" optimize
  }
  Write-Host "agent updated: $(& "$Dir\labctl.cmd" version)"
  return
}

if ($Arg -notmatch '^\d{1,3}$') {
  Write-Host 'Give the computer number at the end of the command, for example: ... ))) 07' -ForegroundColor Red
  return
}
$Name = 'pc-{0:D2}' -f [int]$Arg

Step "Computer name: $Name"
$renamed = $false
if ($env:COMPUTERNAME -ne $Name.ToUpper()) {
  Rename-Computer -NewName $Name -Force -WarningAction SilentlyContinue
  $renamed = $true
}

Step 'OpenSSH Server'
$restartNeeded = $false
if (-not (Get-Service sshd -ErrorAction SilentlyContinue)) {
  try {
    $cap = Add-WindowsCapability -Online -Name 'OpenSSH.Server~~~~0.0.1.0'
    $restartNeeded = [bool]$cap.RestartNeeded
  } catch {
    Write-Host "Windows feature failed: $($_.Exception.Message)"
  }
}
if (-not (Get-Service sshd -ErrorAction SilentlyContinue)) { Install-OpenSshMsi }
Set-Service sshd -StartupType Automatic
# The first start creates C:\ProgramData\ssh with sshd_config and host keys.
if (-not (Start-Sshd)) {
  if ($restartNeeded) {
    throw 'Windows must restart to finish installing OpenSSH. Restart the computer, then run the installer again.'
  }
  # The OpenSSH that comes with Windows is broken here: replace it with the GitHub build.
  Write-Host 'Replacing the Windows OpenSSH with the GitHub build' -ForegroundColor Yellow
  Stop-Service sshd -Force -ErrorAction SilentlyContinue
  try { Remove-WindowsCapability -Online -Name 'OpenSSH.Server~~~~0.0.1.0' | Out-Null } catch { }
  if (Get-Service sshd -ErrorAction SilentlyContinue) { & sc.exe delete sshd | Out-Null; Start-Sleep -Seconds 2 }
  # Host keys with wrong permissions stop every sshd; new ones are created on start.
  Remove-Item "$SshDir\ssh_host_*" -Force -ErrorAction SilentlyContinue
  Install-OpenSshMsi
  Repair-SshdPath
  Set-Service sshd -StartupType Automatic
  if (-not (Start-Sshd)) { throw 'OpenSSH Server does not start. Take a photo of the messages above and send it to the teacher.' }
}

Step "Service admin $AdminUser (SSH key login only)"
if (-not (Get-LocalUser $AdminUser -ErrorAction SilentlyContinue)) {
  # Random password nobody knows: the account is used only with the panel's SSH key.
  $bytes = New-Object byte[] 24
  [Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
  $pw = ConvertTo-SecureString ([Convert]::ToBase64String($bytes) + 'aA1!') -AsPlainText -Force
  New-LocalUser $AdminUser -Password $pw -FullName 'Lab admin' -Description 'Classroom panel (SSH key only)' `
    -PasswordNeverExpires -AccountNeverExpires | Out-Null
}
Enable-LocalUser $AdminUser
try { Add-LocalGroupMember -SID 'S-1-5-32-544' -Member $AdminUser } catch { }
$hide = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon\SpecialAccounts\UserList'
if (-not (Test-Path $hide)) { New-Item -Path $hide -Force | Out-Null }   # never -Force an existing key: it wipes its values
Set-ItemProperty $hide -Name $AdminUser -Value 0 -Type DWord   # not shown on the sign-in screen
Set-PanelAccess

Step "Student: $StudentUser (no admin rights, automatic sign-in)"
$spw = ConvertTo-SecureString $StudentPass -AsPlainText -Force
if (Get-LocalUser $StudentUser -ErrorAction SilentlyContinue) {
  Set-LocalUser $StudentUser -Password $spw
} else {
  New-LocalUser $StudentUser -Password $spw -FullName 'Student' -PasswordNeverExpires -UserMayNotChangePassword | Out-Null
}
Enable-LocalUser $StudentUser
try { Add-LocalGroupMember -SID 'S-1-5-32-545' -Member $StudentUser } catch { }
try { Remove-LocalGroupMember -SID 'S-1-5-32-544' -Member $StudentUser } catch { }
$wl = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
Set-ItemProperty $wl -Name AutoAdminLogon -Value '1' -Type String
Set-ItemProperty $wl -Name DefaultUserName -Value $StudentUser -Type String
Set-ItemProperty $wl -Name DefaultPassword -Value $StudentPass -Type String
Set-ItemProperty $wl -Name DefaultDomainName -Value $Name.ToUpper() -Type String
Remove-ItemProperty $wl -Name AutoLogonCount -ErrorAction SilentlyContinue

# Fast startup off: a real shutdown, so Wake-on-LAN and "Shut Down" from the panel work.
Set-ItemProperty 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager\Power' -Name HiberbootEnabled -Value 0 -Type DWord

Step 'Wake-on-LAN (wired network card only: it does not work over Wi-Fi)'
foreach ($nic in @(Get-NetAdapter -Physical | Where-Object { $_.MediaType -eq '802.3' })) {
  $n = $nic.Name
  try {
    Set-NetAdapterPowerManagement -Name $n -WakeOnMagicPacket Enabled -ErrorAction Stop
    Write-Host "  $($n): on"
  } catch {
    Write-Host "  $($n): not supported by the driver, Wake-on-LAN skipped"
  }
}

Install-Agent

# Removes games and preinstalled apps, turns off telemetry and ads. A failure here does
# not stop the setup: the PC still gets connected to the panel.
try { & "$Dir\optimize.ps1" -Student $StudentUser } catch { Write-Host "Optimization stopped: $($_.Exception.Message)" -ForegroundColor Yellow }

& "$Dir\labctl.cmd" apply
New-Item -ItemType File -Force "$Dir\fresh" | Out-Null
if (-not $renamed) { & "$Dir\labctl.cmd" refresh }

Write-Host ''
$global:LabSetupDone = $true   # read by classroom-setup.cmd
Write-Host "Done: this computer becomes $Name. Restart it now; it appears in the panel within 2 minutes after the restart." -ForegroundColor Green
