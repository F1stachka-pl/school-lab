# Krok 2: liczy punkty: 6 zadań z archiwami i 4 odpowiedzi (razem 10) plus bonus za ukryte nazwy
# w archiwum z hasłem. Szuka na całym pulpicie. Niczego nie zmienia.
#HEAD
if ($No7z) { Write-Output $No7z; return }
if (-not (Test-Path -LiteralPath $dir)) { Write-Output 'brak folderu Paczkomat: najpierw Prepare'; return }
function Has($names, [string[]]$want) { $null -ne $names -and -not @($want | Where-Object { $names -notcontains $_ }).Count }
# 7-Zip sprawdza archiwum tym hasłem: $true, gdy wszystko się zgadza.
function Test-Pass([string]$path, [string]$pw) { & $7z t "-p$pw" -bso0 -bse0 -bsp0 -- $path 2>$null | Out-Null; -not $LASTEXITCODE }
$pts = [ordered]@{}

# 1. Paczka 137 wyjęta, ale nie cały magazyn (najwyżej 5 paczek poza archiwum).
$parcels = @(Get-ChildItem -LiteralPath $desk -File -Recurse -Force -Filter 'paczka-*.txt' -ErrorAction SilentlyContinue)
$pts['paczka 137'] = @($parcels | Where-Object { $_.Name -eq 'paczka-137.txt' }).Count -gt 0
if ($parcels.Count -gt 5) { $pts['paczka 137 (rozpakowany cały magazyn)'] = $false; $pts.Remove('paczka 137') }

# 2-3. Archiwa zmienione w miejscu.
$pts['etykieta w zwrot.zip'] = Has (Names (Join-Path $dir 'zwrot.zip')) 'etykieta.txt', 'formularz zwrotu.txt', 'paragon.txt'
$n = Names (Join-Path $dir 'od nieznajomego.zip')
$pts['bez .exe w od nieznajomego.zip'] = (Has $n 'list.txt', 'zdjecie.jpg') -and -not @($n | Where-Object { $_ -like '*.exe' }).Count

$arcs = Archives
# 4. Części po 1 MB: pierwsza (.001) i reszta o tej samej nazwie, wszystkie zdjęcia w środku.
$pts['zdjęcia w częściach po 1 MB'] = $false
foreach ($a in @($arcs | Where-Object { $_.Extension -eq '.001' })) {
  $base = $a.FullName.Substring(0, $a.FullName.Length - 4)
  $vols = @(Get-ChildItem -LiteralPath $a.DirectoryName -File -Force | Where-Object { $_.FullName -match ('^' + [regex]::Escape($base) + '\.\d{3}$') })
  if ($vols.Count -ge 2 -and -not @($vols | Where-Object { $_.Length -gt 1MB }).Count -and (Has (Names $a.FullName) $Photos)) { $pts['zdjęcia w częściach po 1 MB'] = $true }
}
# 5. Dane klienta z hasłem; bonus: bez hasła 7-Zip nie pokaże nawet nazw.
$pts['Dane klienta z hasłem'] = $false; $hidden = $false
foreach ($a in $arcs) {
  if (-not (Has (Names $a.FullName $Pass) 'umowa.txt', 'dane.txt')) { continue }
  if ((Test-Pass $a.FullName $Pass) -and -not (Test-Pass $a.FullName 'zzz')) {
    $pts['Dane klienta z hasłem'] = $true
    if ($null -eq (Names $a.FullName)) { $hidden = $true }
  }
}
# 6. Przepis w archiwum .exe, które rozpakuje się samo.
$pts['Przepis w .exe'] = [bool]@($arcs | Where-Object { $_.Extension -eq '.exe' -and (Has (Names $_.FullName) 'przepis.txt') }).Count
$fix = @($pts.Keys | Where-Object { -not $pts[$_] })

# Odpowiedzi: numer pytania, a pierwsza linia ze znakiem = po nim niesie odpowiedź.
$Key = @{ 1 = '13'; 2 = '158'; 3 = 'kometa'; 4 = 'cennik' }
$ans = @{}
if (Test-Path -LiteralPath $task) {
  $on = $false; $q = 0
  foreach ($l in [IO.File]::ReadAllLines($task)) {
    if ((Norm $l) -like 'czesc 2*') { $on = $true }
    if (-not $on) { continue }
    if ($l -match '^\s*(\d)\.\s') { $q = [int]$Matches[1] }
    if ($q -and $l -match '=([^=]*)$') {
      if (-not $ans.ContainsKey($q)) { $ans[$q] = (Norm $Matches[1]) -replace '[^a-z0-9]', '' }
      $q = 0
    }
  }
}
# 1-2: sama liczba („13 paczek” też dobrze). 3-4: słowo gdzieś w odpowiedzi („cennik.txt”).
$bad = @(foreach ($k in 1..4) {
  $a = [string]$ans[$k]
  $ok = if ($k -le 2) { ($a -replace '[^0-9]', '') -eq $Key[$k] } else { $a.Contains($Key[$k]) }
  if (-not $ok) { $k }
})
$line = "wynik: $(10 - $fix.Count - $bad.Count)/10 | zadania $(6 - $fix.Count)/6, odpowiedzi $(4 - $bad.Count)/4"
if (-not (Test-Path -LiteralPath $task)) { $line += ' | brak pliku ZADANIE' }
if ($fix.Count) { $line += ' | brak: ' + ($fix -join ', ') }
if ($bad.Count) { $line += ' | złe odpowiedzi: ' + ($bad -join ', ') }
$line += ' | bonus ukryte nazwy: ' + $(if ($hidden) { 'TAK' } else { 'nie' })
Write-Output $line
