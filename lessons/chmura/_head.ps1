$c = Get-Content 'C:\ProgramData\labctl\config.json' -Raw | ConvertFrom-Json
$st = if ($c.student) { [string]$c.student } else { 'student' }
$sid = (Get-LocalUser $st).SID.Value
$hp = (Get-CimInstance Win32_UserProfile -Filter "SID='$sid'").LocalPath
if (-not $hp) { throw "$st jeszcze nie logował się na tym komputerze" }
$desk = Join-Path $hp 'Desktop'
$mat = Join-Path $desk 'Materiały - chmura'
$task = Join-Path $desk 'ZADANIE - chmura.txt'
$photo = 'zdjęcie - wycieczka.jpg'
$state = 'C:\ProgramData\labctl-lesson\chmura.json'          # od Prepare: czas i odcisk zdjęcia
$cloud = 'http://' + ([uri]$c.server).Host + ':8771'          # chmura.py na Macu nauczyciela
function Cloud([string]$path, [string]$post) {
  $wc = New-Object Net.WebClient
  $wc.Proxy = $null
  $wc.Encoding = [Text.Encoding]::UTF8
  $wc.Headers['Content-Type'] = 'application/json'
  $t = if ($post) { $wc.UploadString($cloud + $path, $post) } else { $wc.DownloadString($cloud + $path) }
  $t | ConvertFrom-Json
}
