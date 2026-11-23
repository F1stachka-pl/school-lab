# user-task.ps1 - runs inside the signed-in student's session, hidden.
#   shot    (task labctl-user-shot, started by "labctl screenshot"): saves one small PNG of
#           the primary screen to C:\ProgramData\labctl-user\out\shot.png.
#   stream  (task labctl-user-stream, at sign-in): asks the panel every 2 seconds whether
#           the teacher is looking at Screens; while yes, sends a JPEG about once a second:
#           640 px for the grid ("1"), full resolution and better quality when enlarged ("2").
#           Costs nothing while nobody looks.
# ASCII only: Windows PowerShell 5.1 reads files without a BOM in the legacy code page.
param([string]$Mode = 'shot')
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
Add-Type -TypeDefinition @'
using System.Runtime.InteropServices;
public static class LabDpi { [DllImport("user32.dll")] public static extern bool SetProcessDPIAware(); }
'@
[void][LabDpi]::SetProcessDPIAware()   # real pixels with display scaling (125%, 150%)

function Get-ScreenBitmap([int]$maxWidth) {
  $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
  $full = New-Object System.Drawing.Bitmap $b.Width, $b.Height
  $g = [System.Drawing.Graphics]::FromImage($full)
  try { $g.CopyFromScreen($b.Location, [System.Drawing.Point]::Empty, $b.Size) } finally { $g.Dispose() }
  $w = [math]::Min($maxWidth, $b.Width)
  $h = [int]($b.Height * $w / $b.Width)
  $small = New-Object System.Drawing.Bitmap $w, $h
  $g = [System.Drawing.Graphics]::FromImage($small)
  $g.InterpolationMode = [System.Drawing.Drawing2D.InterpolationMode]::HighQualityBilinear
  $g.DrawImage($full, 0, 0, $w, $h)
  $g.Dispose(); $full.Dispose()
  return $small
}

if ($Mode -eq 'stream') {
  # One stream per session.
  $created = $false
  $mutex = New-Object Threading.Mutex($true, 'Local\labctl-stream', [ref]$created)
  if (-not $created) { exit 0 }
  $cfgFile = 'C:\ProgramData\labctl-user\screen.json'
  $jpeg = [System.Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' }
  function New-Quality([long]$q) {
    $p = New-Object System.Drawing.Imaging.EncoderParameters 1
    $p.Param[0] = New-Object System.Drawing.Imaging.EncoderParameter ([System.Drawing.Imaging.Encoder]::Quality), $q
    return $p
  }
  $grid = New-Quality 55
  $hd = New-Quality 80
  $web = New-Object System.Net.WebClient
  $cfg = $null; $cfgAge = 0
  while ($true) {
    try {
      if (-not $cfg -or ((Get-Date) - $cfgAge).TotalMinutes -gt 5) {   # server address may change
        $cfg = Get-Content $cfgFile -Raw | ConvertFrom-Json; $cfgAge = Get-Date
      }
      $q = "name=$($cfg.name)&k=$($cfg.key)"
      $want = $web.DownloadString("$($cfg.server)/screen/wanted?$q").Trim()
      if ($want -ne '1' -and $want -ne '2') { Start-Sleep -Seconds 2; continue }
      $big = $want -eq '2'
      $bmp = Get-ScreenBitmap $(if ($big) { 4096 } else { 640 })
      $ms = New-Object System.IO.MemoryStream
      $bmp.Save($ms, $jpeg, $(if ($big) { $hd } else { $grid })); $bmp.Dispose()
      $web.Headers['Content-Type'] = 'image/jpeg'
      [void]$web.UploadData("$($cfg.server)/screen/push?$q", 'POST', $ms.ToArray())
      $ms.Dispose()
      Start-Sleep -Milliseconds 700
    } catch {
      Start-Sleep -Seconds 5   # lock screen, panel closed, no network: try again later
    }
  }
}

$thumb = Get-ScreenBitmap 640
$dir = 'C:\ProgramData\labctl-user\out'
$tmp = Join-Path $dir ('shot-' + [guid]::NewGuid() + '.tmp')
$thumb.Save($tmp, [System.Drawing.Imaging.ImageFormat]::Png)
Move-Item -Force $tmp (Join-Path $dir 'shot.png')
