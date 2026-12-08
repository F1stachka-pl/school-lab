$c = Get-Content 'C:\ProgramData\labctl\config.json' -Raw | ConvertFrom-Json
$st = if ($c.student) { [string]$c.student } else { 'student' }
$sid = (Get-LocalUser $st).SID.Value
$hp = (Get-CimInstance Win32_UserProfile -Filter "SID='$sid'").LocalPath
if (-not $hp) { throw "$st jeszcze nie logował się na tym komputerze" }
$desk = Join-Path $hp 'Desktop'
$dir = Join-Path $desk 'Paczkomat'
$task = Join-Path $desk 'ZADANIE - paczkomat.txt'
$7z = "$env:ProgramFiles\7-Zip\7z.exe"
$No7z = if (-not (Test-Path -LiteralPath $7z)) { 'brak 7-Zip na tym komputerze: Setup → Programs → 7-Zip → Send' }
# Magazyn: paczki 101-160, litera = miasto paczki o tym numerze (137 w Gdańsku, największa 158 w Poznaniu).
$Map = 'RRKKRWRRGKWGKWRWRGGPKPWKGPRRPRGKWPRGGKKKWRRKWPGGPGGWWPPKKPPK'
$City = @{ G = 'Gdańsk'; K = 'Kraków'; P = 'Poznań'; W = 'Warszawa'; R = 'Wrocław' }
$Pass = 'Kurier2026'      # hasło do folderu Dane klienta (zadanie 5)
$Code = '583921'          # kod odbioru skrytki 17 (zadanie 7)
$Photos = @('wakacje-1.jpg', 'wakacje-2.jpg', 'wakacje-3.jpg')
# Nazwy plików, które przynosi lekcja (do sprzątania): bez wielkich liter i polskich znaków.
$Mine = @('etykieta.txt', 'list.txt', 'zdjecie.jpg', 'darmowe_doladowanie.exe', 'umowa.txt', 'dane.txt',
  'przepis.txt', 'nagroda.txt', 'regulamin.txt', 'cennik.txt', 'kontakt.txt', 'mapa skrytek.txt',
  'formularz zwrotu.txt', 'paragon.txt', 'sms.txt') + $Photos + @(101..160 | ForEach-Object { "paczka-$_.txt" })
function Norm([string]$s) { (($s.Trim().ToLower() -replace 'ł', 'l').Normalize([Text.NormalizationForm]::FormD) -replace '\p{Mn}', '') }
Add-Type -AssemblyName System.IO.Compression
# Nazwy plików w archiwum (bez folderów), znormalizowane, przez 7-Zip; $null, gdy 7-Zip go nie otworzy.
# Złe hasło zzz: archiwum z ukrytymi nazwami bez hasła się nie otworzy.
function Names([string]$path, [string]$pw = 'zzz') {
  if ($No7z) { return $null }
  $out = @(& $7z l -slt "-p$pw" -sccUTF-8 -- $path 2>$null)
  if ($LASTEXITCODE) { return $null }
  # Przed linią z kreskami 7-Zip opisuje samo archiwum, po niej są pliki.
  $i = [array]::IndexOf($out, '----------')
  , @($out[($i + 1)..($out.Count)] | Where-Object { $_ -like 'Path = *' } | ForEach-Object { Norm (Split-Path ($_.Substring(7)) -Leaf) })
}
# Archiwa ucznia na pulpicie: wszystko, co 7-Zip otworzy, oprócz plików przyniesionych przez Prepare.
function Archives {
  $since = if (Test-Path -LiteralPath $task) { (Get-Item -LiteralPath $task).CreationTime } else { [datetime]::MinValue }
  @(Get-ChildItem -LiteralPath $desk -File -Recurse -Force -ErrorAction SilentlyContinue | Where-Object {
      $_.LastWriteTime -gt $since -and $_.Extension -match '^\.(zip|7z|rar|exe|001|tar|gz)$' -and $_.Name -notmatch '\.0(0[2-9]|[1-9]\d)$'
    })
}
