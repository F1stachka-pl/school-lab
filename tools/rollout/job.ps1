# job.ps1 - unattended installs on one PC, then the PC shuts down.
# Runs as SYSTEM from the scheduled task "labctl-job" (tools/rollout/start.py sets it up).
#  1. All programs from the panel's list that this PC is missing ("labctl sync-apps-run"),
#     taken from -Source (the seed PC, tools/rollout/seed.ps1) when the Mac is away.
#  2. -Roblox: Roblox Studio for the student (installs per user only, so the official
#     installer runs in the student's session).
#  3. Report, restore the internet switch, shut down. -Deadline is only a safety net.
# Status: C:\ProgramData\labctl\job.status, log job.log, pushes to ntfy.sh.
# ASCII only: Windows PowerShell 5.1 reads files without a BOM in the legacy code page.
param([string]$Source = '', [switch]$Roblox, [string]$Deadline = '22:00', [string]$Topic = '')
$ErrorActionPreference = 'Stop'
$Dir = 'C:\ProgramData\labctl'
$End = [datetime]::Today.Add([timespan]::Parse($Deadline))
$Conf = Get-Content "$Dir\config.json" -Raw | ConvertFrom-Json
$RbxUrl = 'https://setup.rbxcdn.com/version-8d7a1009c17e4ff8-RobloxStudioInstaller.exe'
$RbxSha = 'A0C1BB12FC1A78FFD74FA28442BBD8C54BC0933FA65C61B2605BB2011B108533'
$UDir = 'C:\ProgramData\labctl-user\rbx'
$Versions = 'C:\Users\student\AppData\Local\Roblox\Versions'

function Say([string]$s, [switch]$Push) {
  [IO.File]::WriteAllText("$Dir\job.status", ((Get-Date).ToString('HH:mm') + ' ' + $s), [Text.Encoding]::ASCII)
  Add-Content -Path "$Dir\job.log" -Value ((Get-Date).ToString('HH:mm:ss') + ' ' + $s) -Encoding ASCII
  if ($Push -and $Topic) {
    try { Invoke-RestMethod -UseBasicParsing -Method Post -Uri "https://ntfy.sh/$Topic" -Body ($env:COMPUTERNAME.ToLower() + ': ' + $s) -TimeoutSec 15 | Out-Null } catch { }
  }
}

$netWas = 'on'
try { $netWas = [string](Get-Content "$Dir\state.json" -Raw | ConvertFrom-Json).net } catch { }

function Stop-PC([string]$why) {
  Stop-Process -Name RobloxStudioInstaller, RobloxStudioBeta, RobloxCrashHandler -Force -ErrorAction SilentlyContinue
  Unregister-ScheduledTask -TaskName 'labctl-rbx-install' -Confirm:$false -ErrorAction SilentlyContinue
  Remove-Item $UDir -Recurse -Force -ErrorAction SilentlyContinue
  Say "SHUTDOWN $why" -Push          # before the internet goes off again
  if ($netWas -eq 'off') { try { & "$Dir\labctl.cmd" net off | Out-Null } catch { } }
  Unregister-ScheduledTask -TaskName 'labctl-job' -Confirm:$false -ErrorAction SilentlyContinue
  Remove-Item "$Dir\job.ps1" -Force -ErrorAction SilentlyContinue
  & shutdown.exe /s /t 180 /c "Komputer wylaczy sie za 3 minuty ($why)."
  exit 0
}

function Test-Studio {
  [bool](Get-ChildItem $Versions -Directory -ErrorAction SilentlyContinue | Where-Object { Test-Path "$($_.FullName)\RobloxStudioBeta.exe" })
}

# Which programs of the list are missing here (agent state C:\ProgramData\labctl\apps.json).
function Get-Missing($catalog) {
  $st = @{}
  try { $s = Get-Content "$Dir\apps.json" -Raw | ConvertFrom-Json; foreach ($p in $s.PSObject.Properties) { $st[$p.Name] = $p.Value } } catch { }
  @($catalog | Where-Object { -not $_.removed -and -not ($st[$_.id] -and $st[$_.id].ok -and $st[$_.id].sha256 -eq $_.sha256) } | ForEach-Object { $_.name })
}

Say 'START' -Push
& "$Dir\labctl.cmd" net on | Out-Null      # web installers and Roblox need the internet
$server = if ($Source) { $Source } else { $Conf.server }

# 1. Programs. Wait for the source (the seed may still be copying from the Mac).
$catalog = $null
while (-not $catalog) {
  if ((Get-Date) -ge $End) { Stop-PC 'koniec czasu, brak zrodla programow' }
  try { $catalog = @(Invoke-RestMethod -UseBasicParsing -Uri ($server + '/apps.json?t=' + $Conf.token) -TimeoutSec 20 | ForEach-Object { $_ }) }
  catch { Say ('WAIT source ' + $server + ': ' + $_.Exception.Message); Start-Sleep -Seconds 30 }
}
for ($try = 1; $try -le 3; $try++) {
  $missing = Get-Missing $catalog
  if (-not $missing.Count) { break }
  if ((Get-Date) -ge $End) { break }
  Say ("PROGRAMS (try $try): " + ($missing -join ', ')) -Push
  & "$Dir\labctl.cmd" sync-apps-run retry "source=$server" *>&1 | ForEach-Object { Add-Content -Path "$Dir\job.log" -Value ('    ' + $_) -Encoding ASCII }
}
$missing = Get-Missing $catalog
$summary = if ($missing.Count) { 'BRAK: ' + ($missing -join ', ') } else { "programy OK ($(@($catalog | Where-Object { -not $_.removed }).Count))" }
Say $summary -Push

# 2. Roblox Studio for the student.
if ($Roblox -and -not (Test-Studio)) {
  New-Item -ItemType Directory -Force $UDir | Out-Null
  & icacls.exe $UDir /grant '*S-1-5-32-545:(OI)(CI)RX' | Out-Null
  $f = "$UDir\RobloxStudioInstaller.exe"
  for ($try = 1; $try -le 3 -and -not (Test-Studio); $try++) {
    if ((Get-Date) -ge $End) { break }
    try {
      if (-not (Test-Path $f) -or (Get-FileHash $f).Hash -ne $RbxSha) {
        Invoke-WebRequest -UseBasicParsing -Uri $RbxUrl -OutFile $f -TimeoutSec 600
        if ((Get-FileHash $f).Hash -ne $RbxSha) { throw 'installer checksum differs' }
      }
      $p = New-ScheduledTaskPrincipal -UserId 'student' -LogonType Interactive
      $a = New-ScheduledTaskAction -Execute $f
      Register-ScheduledTask -TaskName 'labctl-rbx-install' -Principal $p -Action $a -Force | Out-Null
      Start-ScheduledTask 'labctl-rbx-install'
      Say "ROBLOX installing (try $try)" -Push
      $t0 = Get-Date
      Start-Sleep -Seconds 20
      # Done = Studio exe present and no installer left. A stuck installer is killed after 40 min.
      while ($true) {
        $inst = @(Get-Process -Name RobloxStudioInstaller -ErrorAction SilentlyContinue)
        if ((Test-Studio) -and -not $inst.Count) { break }
        if (-not $inst.Count -and ((Get-Date) - $t0).TotalMinutes -gt 2) { throw 'installer ended without Studio' }
        if (((Get-Date) - $t0).TotalMinutes -gt 40) { throw 'installer stuck for 40 minutes' }
        if ((Get-Date) -ge $End) { throw 'deadline' }
        Start-Sleep -Seconds 15
      }
      Start-Sleep -Seconds 10
    } catch {
      Stop-Process -Name RobloxStudioInstaller -Force -ErrorAction SilentlyContinue
      Say ("ROBLOX retry $try " + $_.Exception.Message)
      Start-Sleep -Seconds 30
    }
  }
}
if ($Roblox) { $summary += $(if (Test-Studio) { ', Roblox Studio OK' } else { ', Roblox Studio BRAK' }) }
Stop-PC $summary
