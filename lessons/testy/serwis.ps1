# Self-test of the Computer Service lesson (grade 9) on a test computer: for each made-up student it
# runs Clean Up, Prepare, fills the report (from this PC's real data, sloppy or copied from a
# neighbour), uninstalls Super Pasek or not, sets the text size, answers the quiz, runs Check and
# compares the points. Restores the text size at the end. Last line: "test serwis: N/M ok".
#INCLUDE serwis/_head.ps1 AS $Head
#INCLUDE serwis/1-przygotuj.ps1 AS $Prepare
#INCLUDE serwis/2-sprawdz.ps1 AS $Check
#INCLUDE serwis/3-sprzatnij.ps1 AS $Clean
. $Head
$T = Truth
$docs = Join-Path $hp 'Documents'
$copy = Join-Path $docs 'raport.txt'
$utf8 = New-Object Text.UTF8Encoding $true
function Scale([int]$v) {
  Mount-Hive
  try { New-ItemProperty -LiteralPath "$R\Software\Microsoft\Accessibility" -Name TextScaleFactor -Value $v -PropertyType DWord -Force | Out-Null } finally { Dismount-Hive }
}
function Uninstall([string]$how) {
  Mount-Hive
  try {
    if ($how -eq 'full') { Remove-Item -LiteralPath $AppKey -Recurse -Force; Remove-Item -LiteralPath $App -Recurse -Force; Remove-Item -LiteralPath $AppLnk, $AppMenu -Force -ErrorAction SilentlyContinue }
    if ($how -eq 'shortcut') { Remove-Item -LiteralPath $AppLnk -Force }
    if ($how -eq 'folder') { Remove-Item -LiteralPath $App -Recurse -Force }
  } finally { Dismount-Hive }
}
# Fills the report Prepare made: $v maps a label start (normalized) to the value. $next: value on the next line.
function Fill([hashtable]$v, [switch]$next, [string]$to = $report) {
  $out = foreach ($l in ([IO.File]::ReadAllText($report) -split "\r?\n")) {
    $n = (Norm $l).Trim()
    $k = @($v.Keys | Where-Object { $n.StartsWith($_) })
    if ($k.Count) { if ($next) { $l; $v[$k[0]] } else { $l.TrimEnd() + ' ' + $v[$k[0]] } } else { $l }
  }
  [void][IO.Directory]::CreateDirectory((Split-Path $to))
  [IO.File]::WriteAllText($to, (@($out) -join "`r`n"), $utf8)
}
function Quiz([string[]]$a) {
  $k = 0
  $out = foreach ($l in ([IO.File]::ReadAllText($quiz) -split "\r?\n")) { if ($l -match '^\s*Odpowiedź:' -and $k -lt $a.Count) { $l.TrimEnd() + ' ' + $a[$k]; $k++ } else { $l } }
  [IO.File]::WriteAllText($quiz, (@($out) -join "`r`n"), $utf8)
}
$edition = ($T.Caption -replace '^Microsoft\s+', '')
$ver = @($T.Version)[0]
$gpu = if ($T.Gpus.Count) { $T.Gpus[0] } else { 'brak' }
$drv = if ($T.Drivers.Count) { $T.Drivers[0] } else { 'brak' }
$net = if ($T.Nets.Count) { $T.Nets[0] } else { 'brak' }
$ram = ('{0:0.00} GB' -f $T.RamGB)
$Right = @{
  'nazwa komputera' = $T.Name; 'system operacyjny' = $edition; 'wersja systemu' = $ver; 'typ systemu' = $(if ($T.Is64) { '64-bitowy system operacyjny' } else { '32-bitowy' })
  'zainstalowana pamiec' = $ram; 'karta graficzna' = $gpu; 'wersja sterownika' = $drv; 'karta sieciowa' = $net
  'photomax pro' = 'shareware'; 'openpaint' = 'open source'; 'freezip lite' = 'freeware'; 'biuro office 2026' = 'komercyjna'
  'odpowiedz' = $(if ($T.Galaxy) { 'tak' } else { 'nie' })
}
$Sloppy = @{
  'nazwa komputera' = $T.Name.ToLower(); 'system operacyjny' = ($edition.ToLower() -replace 'windows', 'win'); 'wersja systemu' = $T.Build; 'typ systemu' = $(if ($T.Is64) { 'x64' } else { 'x86 32' })
  'zainstalowana pamiec' = (('{0:0.0}' -f $T.Usable) -replace '\.', ','); 'karta graficzna' = ($gpu.ToLower() -replace '\(r\)|\(tm\)', ''); 'wersja sterownika' = $drv; 'karta sieciowa' = $net.ToLower()
  'photomax pro' = 'умовно-безкоштовна'; 'openpaint' = 'відкрита (GPL)'; 'freezip lite' = 'безкоштовна'; 'biuro office 2026' = 'комерційна'
  'odpowiedz' = $(if ($T.Galaxy) { 'Так' } else { 'ні' })
}
$Copied = $Right.Clone()
$Copied['nazwa komputera'] = 'PC-99'
foreach ($k in @('photomax pro', 'openpaint', 'freezip lite', 'biuro office 2026')) { $Copied[$k] = 'freeware' }
$Copied['odpowiedz'] = $(if ($T.Galaxy) { 'nie' } else { 'tak' })
$right = @('A', 'B', 'C', 'A', 'B', 'A', 'B', 'C')

$cases = @(
  @{ n = 'nothing done'; w = 0; q = 0; do = { Scale 100 } },
  @{ n = 'perfect'; w = 15; q = 8; do = { Fill $Right; Uninstall 'full'; Scale 125; Quiz $right } },
  @{ n = 'sloppy: next lines, Ukrainian, copy in Documents, only shortcut deleted'; w = 14; q = 8; note = 'tylko skrót'; do = {
      Fill $Sloppy -next -to $copy; Uninstall 'shortcut'; Scale 150; Quiz @('a', 'в', 'с', 'А', 'b', 'a', 'B', 'c') } },
  @{ n = 'copied from a neighbour, folder deleted by hand'; w = 8; q = 3; note = 'inny komputer'; do = {
      Fill $Copied; Uninstall 'folder'; Scale 100; Quiz @('A', 'A', 'A', 'A', 'A', 'A', 'A', 'A') } }
)
$before = 100
Mount-Hive; try { $before = Text-Scale } finally { Dismount-Hive }
$ok = 0
$fail = @()
foreach ($t in $cases) {
  try {
    Remove-Item -LiteralPath $copy -Force -ErrorAction SilentlyContinue
    & $Clean | Out-Null
    Scale 100
    & $Prepare | Out-Null
    & $t.do
    $out = ((& $Check) | Out-String).Trim()
  } catch { $out = 'ERROR: ' + $_.Exception.Message }
  $w = -1; $q = -1
  if ($out -match 'wynik:\s*(\d+)/15') { $w = [int]$Matches[1] }
  if ($out -match 'quiz:\s*(\d+)/8') { $q = [int]$Matches[1] }
  $good = $w -eq $t.w -and $q -eq $t.q -and (-not $t.note -or $out -match [regex]::Escape($t.note))
  if ($good) { $ok++; Write-Output "ok    $($t.n)" }
  else { $fail += $t.n; Write-Output "FAIL  $($t.n): expected $($t.w)/15 quiz $($t.q)/8$(if ($t.note) { ", note '$($t.note)'" })`n      got: $out" }
}
Remove-Item -LiteralPath $copy -Force -ErrorAction SilentlyContinue
& $Clean | Out-Null
Scale $before
Write-Output "this PC: $edition, $ver, $ram, GPU $gpu ($drv), NET $net, Galaxy $($T.Galaxy)"
Write-Output "test serwis: $ok/$($cases.Count) ok$(if ($fail.Count) { ' | FAIL: ' + ($fail -join '; ') })"
