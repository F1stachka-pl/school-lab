$c = Get-Content 'C:\ProgramData\labctl\config.json' -Raw | ConvertFrom-Json
$st = if ($c.student) { [string]$c.student } else { 'student' }
$sid = (Get-LocalUser $st).SID.Value
$hp = (Get-CimInstance Win32_UserProfile -Filter "SID='$sid'").LocalPath
if (-not $hp) { throw "$st jeszcze nie logował się na tym komputerze" }
$desk = Join-Path $hp 'Desktop'
$site = Join-Path $desk 'Moja strona'
$task = Join-Path $desk 'ZADANIE - pierwsza strona.txt'
$page = Join-Path $site 'index.html'
# Ustawienia VS Code ucznia: Prepare zakłada je tylko, gdy ich nie było (znacznik), Clean Up je wtedy usuwa.
$vsSet = Join-Path $hp 'AppData\Roaming\Code\User\settings.json'
$mark = 'C:\ProgramData\labctl\www-settings.txt'
$Code = @("$env:ProgramFiles\Microsoft VS Code\Code.exe", (Join-Path $hp 'AppData\Local\Programs\Microsoft VS Code\Code.exe')) |
  Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
# Bez wielkich liter i polskich znaków.
function Norm([string]$s) { (($s.Trim().ToLower() -replace 'ł', 'l').Normalize([Text.NormalizationForm]::FormD) -replace '\p{Mn}', '') }
