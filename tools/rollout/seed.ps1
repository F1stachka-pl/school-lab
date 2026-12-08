# seed.ps1 - one PC serves the program files to the others while the Mac is away.
# Runs as SYSTEM from the scheduled task "labctl-seed" (tools/rollout/start.py sets it up).
# While the Mac is still here it copies the panel's program list and every file the panel
# has, then serves them like the panel does (/apps.json, /apps/<id>) on port 8766 until the
# deadline. Then it cleans up after itself and shuts the PC down.
# Status: C:\ProgramData\labctl\seed.status, log seed.log, pushes to ntfy.sh.
# ASCII only: Windows PowerShell 5.1 reads files without a BOM in the legacy code page.
param([string]$Deadline = '18:00', [int]$Port = 8766, [string]$Topic = '')
$ErrorActionPreference = 'Stop'
$Dir = 'C:\ProgramData\labctl'
$Store = "$Dir\seed"
$End = [datetime]::Today.Add([timespan]::Parse($Deadline))
$Conf = Get-Content "$Dir\config.json" -Raw | ConvertFrom-Json
$Rule = 'labctl-seed'

function Say([string]$s, [switch]$Push) {
  [IO.File]::WriteAllText("$Dir\seed.status", ((Get-Date).ToString('HH:mm') + ' ' + $s), [Text.Encoding]::ASCII)
  Add-Content -Path "$Dir\seed.log" -Value ((Get-Date).ToString('HH:mm:ss') + ' ' + $s) -Encoding ASCII
  if ($Push -and $Topic) {
    try { Invoke-RestMethod -UseBasicParsing -Method Post -Uri "https://ntfy.sh/$Topic" -Body ('seed ' + $env:COMPUTERNAME.ToLower() + ': ' + $s) -TimeoutSec 15 | Out-Null } catch { }
  }
}

function Stop-Seed([string]$why) {
  Say "SHUTDOWN $why" -Push
  try { Remove-NetFirewallRule -DisplayName $Rule -ErrorAction SilentlyContinue } catch { }
  Remove-Item $Store -Recurse -Force -ErrorAction SilentlyContinue
  Unregister-ScheduledTask -TaskName 'labctl-seed' -Confirm:$false -ErrorAction SilentlyContinue
  Remove-Item "$Dir\seed.ps1" -Force -ErrorAction SilentlyContinue
  & shutdown.exe /s /t 180 /c "Komputer wylaczy sie za 3 minuty ($why)."
  exit 0
}

# Download with resume: classroom Wi-Fi drops long downloads.
function Get-File([string]$url, [string]$file, [long]$size) {
  for ($i = 0; $i -lt 40; $i++) {
    $have = 0
    if (Test-Path $file) { $have = (Get-Item $file).Length }
    if ($size -gt 0 -and $have -ge $size) { return }
    try {
      $req = [Net.HttpWebRequest]::Create($url)
      $req.Timeout = 30000; $req.ReadWriteTimeout = 60000
      if ($have -gt 0) { $req.AddRange([long]$have) }
      $resp = $req.GetResponse()
      try {
        if ($size -le 0) { $size = $have + $resp.ContentLength }
        $mode = if ($have -gt 0 -and [int]$resp.StatusCode -eq 206) { 'Append' } else { 'Create' }
        $in = $resp.GetResponseStream(); $out = New-Object IO.FileStream($file, $mode, 'Write')
        try { $in.CopyTo($out, 262144) } finally { $out.Close(); $in.Close() }
      } finally { $resp.Close() }
    } catch {
      if ($_.Exception.Message -match '\(404\)|\(403\)') { throw }
      Say ('RETRY ' + $_.Exception.Message); Start-Sleep -Seconds 10
    }
  }
  throw 'download keeps failing'
}

New-Item -ItemType Directory -Force $Store | Out-Null
Say 'START: copying programs from the panel'
$catalog = @(Invoke-RestMethod -UseBasicParsing -Uri ($Conf.server + '/apps.json?t=' + $Conf.token) -TimeoutSec 30 | ForEach-Object { $_ })
$keep = @()
foreach ($app in $catalog) {
  if ($app.removed) { $keep += $app; continue }
  $file = "$Store\$($app.id).$($app.kind)"
  try {
    if (-not ((Test-Path $file) -and (Get-FileHash $file).Hash -eq $app.sha256.ToUpper())) {
      Say "DL $($app.name)"
      Get-File ($Conf.server + '/apps/' + $app.id + '?t=' + $Conf.token) $file 0
      if ((Get-FileHash $file).Hash -ne $app.sha256.ToUpper()) { Remove-Item $file -Force; throw 'checksum differs' }
    }
    $keep += $app
  } catch {
    Remove-Item $file -Force -ErrorAction SilentlyContinue
    # Programs with an internet link still go to the list: the PCs fetch them from the internet.
    if ($app.web_url -or $app.itch_page) { $keep += $app; Say "$($app.name): not on the panel, PCs use the internet" }
    else { Say "$($app.name): skipped ($($_.Exception.Message))" }
  }
}
[IO.File]::WriteAllText("$Store\apps.json", (ConvertTo-Json @($keep) -Depth 6), (New-Object Text.UTF8Encoding $false))

try { Remove-NetFirewallRule -DisplayName $Rule -ErrorAction SilentlyContinue } catch { }
New-NetFirewallRule -DisplayName $Rule -Direction Inbound -Protocol TCP -LocalPort $Port -RemoteAddress LocalSubnet -Action Allow | Out-Null
$http = New-Object Net.HttpListener
$http.Prefixes.Add("http://+:$Port/")
$http.Start()
$names = ($keep | Where-Object { -not $_.removed } | ForEach-Object { $_.name }) -join ', '
Say "READY port $Port, until $Deadline : $names" -Push

$pending = $http.GetContextAsync()
while ((Get-Date) -lt $End) {
  if (-not $pending.Wait(15000)) { continue }
  $ctx = $pending.Result
  $pending = $http.GetContextAsync()
  $res = $ctx.Response
  try {
    $path = $ctx.Request.Url.AbsolutePath
    if ($ctx.Request.QueryString['t'] -ne $Conf.token -and $path -ne '/ping') { $res.StatusCode = 403; continue }
    $file = $null
    if ($path -eq '/ping') { $bytes = [Text.Encoding]::ASCII.GetBytes('seed'); $res.OutputStream.Write($bytes, 0, $bytes.Length); continue }
    if ($path -eq '/apps.json') { $file = "$Store\apps.json" }
    elseif ($path -match '^/apps/([0-9a-f]{8})$') {
      $id = $Matches[1]
      $file = @(Get-ChildItem $Store -Filter "$id.*" | Select-Object -First 1 | ForEach-Object FullName)[0]
    }
    if (-not $file -or -not (Test-Path $file)) { $res.StatusCode = 404; continue }
    Say ('SEND ' + (Split-Path $file -Leaf) + ' to ' + $ctx.Request.RemoteEndPoint.Address)
    $fs = [IO.File]::OpenRead($file)
    try {
      $res.ContentLength64 = $fs.Length
      $fs.CopyTo($res.OutputStream, 262144)
    } finally { $fs.Close() }
  } catch {
    Say ('ERR ' + $_.Exception.Message)
  } finally {
    try { $res.Close() } catch { }
  }
}
$http.Stop()
Stop-Seed 'koniec czasu zrodla'
