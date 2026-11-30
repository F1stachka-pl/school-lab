$c = Get-Content 'C:\ProgramData\labctl\config.json' -Raw | ConvertFrom-Json
$st = if ($c.student) { [string]$c.student } else { 'student' }
$sid = (Get-LocalUser $st).SID.Value
$hp = (Get-CimInstance Win32_UserProfile -Filter "SID='$sid'").LocalPath
if (-not $hp) { throw "$st jeszcze nie logował się na tym komputerze" }
$desk = Join-Path $hp 'Desktop'
$isl = Join-Path $desk 'Wyspa skarbów'
$task = Join-Path $desk 'ZADANIE - wyspa skarbów.txt'
$bin = "C:\`$Recycle.Bin\$sid"
$Hollow = Join-Path $isl 'Las\Stara dębina\Dziupla'          # tu leży mapa.jpg (do skopiowania)
$Chest = Join-Path $isl 'Jaskinia\Ciemny korytarz\Skrzynia'   # 5 monet (do przeniesienia), cel skrótu
$Falls = Join-Path $isl 'Wodospad'                            # IMG_2047.jpg ma się nazywać papuga.jpg
$Coins = @('moneta 1.txt', 'moneta 2.txt', 'moneta 3.txt', 'moneta 4.txt', 'moneta 5.txt')
$Word = 'PIRAT'                                               # litery na monetach, po kolei
$Photo = 'IMG_2047.jpg'
$Traps = @('Plaża', 'Las', 'Jaskinia\Ciemny korytarz')        # w każdym z tych folderów pułapka.txt
$Decoys = @('Plaża\muszelka.jpg', 'Las\liść.jpg', 'Port\statek.jpg')   # tych nie wolno usunąć
# Bez wielkich liter i polskich znaków: „Moj skarbiec” = „Mój skarbiec”.
function Norm([string]$s) { (($s.Trim().ToLower() -replace 'ł', 'l').Normalize([Text.NormalizationForm]::FormD) -replace '\p{Mn}', '') }
function Files([string]$root) {
  if (-not $root -or -not (Test-Path -LiteralPath $root)) { return @() }
  @(Get-ChildItem -LiteralPath $root -File -Recurse -Force -ErrorAction SilentlyContinue)
}
# Skróty (.lnk) na pulpicie ucznia: nazwa pliku i ścieżka, na którą wskazują.
function Shortcuts {
  $sh = New-Object -ComObject WScript.Shell
  foreach ($f in @(Get-ChildItem -LiteralPath $desk -Filter '*.lnk' -File -Force -ErrorAction SilentlyContinue)) {
    $t = ''
    try { $t = [string]$sh.CreateShortcut($f.FullName).TargetPath } catch { }
    [pscustomobject]@{ File = $f; Target = $t }
  }
}
