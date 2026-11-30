# Krok 2: sprawdza 8 zadań z Wyspy skarbów i liczy punkty, pokazuje, czego brakuje.
# Mój skarbiec zalicza na pulpicie albo w Wyspie skarbów. Niczego nie zmienia.
#HEAD
if (-not (Test-Path -LiteralPath $isl)) { Write-Output 'brak folderu Wyspa skarbów na pulpicie (najpierw Prepare)'; return }
$vault = $null
foreach ($root in $desk, $isl) {
  $d = Get-ChildItem -LiteralPath $root -Directory -Force -ErrorAction SilentlyContinue |
    Where-Object { (Norm $_.Name) -eq 'moj skarbiec' } | Select-Object -First 1
  if ($d) { $vault = $d.FullName; break }
}
$inVault = @(Files $vault)
$onIsland = @(Files $isl)
$pts = [ordered]@{}
$pts['1 skarbiec'] = [bool]$vault

# 2: kopia mapy w skarbcu, a oryginał nadal w dziupli.
$mapV = [bool]@($inVault | Where-Object { (Norm $_.Name) -like 'mapa*' }).Count
$mapI = Test-Path -LiteralPath (Join-Path $Hollow 'mapa.jpg')
$k = if ($mapV -and $mapI) { '2 mapa skopiowana' } elseif ($mapV) { '2 mapa (przeniesiona, a miała być skopiowana)' } else { '2 mapa' }
$pts[$k] = $mapV -and $mapI

# 3: 5 monet w folderze Monety w skarbcu, w skrzyni żadnej.
$coinDir = if ($vault) { Get-ChildItem -LiteralPath $vault -Directory -Force -ErrorAction SilentlyContinue | Where-Object { (Norm $_.Name) -eq 'monety' } | Select-Object -First 1 }
$got = @((Files $(if ($coinDir) { $coinDir.FullName })) | Where-Object { (Norm $_.Name) -like 'moneta*' }).Count
$left = @((Files $Chest) | Where-Object { (Norm $_.Name) -like 'moneta*' }).Count
$k = "3 monety w Monety ($got/5" + $(if ($left) { ", w skrzyni zostało $left" } else { '' }) + ')'
if (-not $coinDir) { $k = "3 folder Monety" }
$pts[$k] = $got -ge 5 -and -not $left

# 4: plik hasło w skarbcu z hasłem z monet. „hasło.txt.txt” też się liczy (ukryte rozszerzenia).
$pw = @($inVault | Where-Object { (Norm $_.Name) -like 'haslo*' })
$pwOk = [bool]@($pw | Where-Object {
  $t = ''; try { $t = [IO.File]::ReadAllText($_.FullName) } catch { }
  (Norm $t) -match (Norm $Word)
}).Count
$pts[$(if ($pw.Count -and -not $pwOk) { '4 hasło (plik jest, hasło złe)' } else { '4 hasło' })] = $pwOk

# 5: zdjęcie ze zmienioną nazwą (papuga), bez starej nazwy.
$parrot = [bool]@($onIsland + $inVault | Where-Object { (Norm $_.Name) -match '^papuga' }).Count
$pts['5 papuga'] = $parrot -and -not @($onIsland + $inVault | Where-Object { $_.Name -eq $Photo }).Count

# 6: żadnej pułapki na wyspie ani w skarbcu.
$traps = @($onIsland + $inVault | Where-Object { (Norm $_.Name) -like 'pulapka*' }).Count
$pts["6 pułapki (zostało $traps)"] = $traps -eq 0

# 7 i 8: skróty na pulpicie.
$lnk = @(Shortcuts)
$pts['7 skrót do Skrzyni'] = [bool]@($lnk | Where-Object { $_.Target -and (Norm $_.Target.TrimEnd('\')) -eq (Norm $Chest) }).Count
$pts['8 skrót do Painta'] = [bool]@($lnk | Where-Object { $_.Target -and (Norm (Split-Path $_.Target -Leaf)) -eq 'mspaint.exe' }).Count

$miss = @($pts.Keys | Where-Object { -not $pts[$_] })
$line = "wynik: $($pts.Count - $miss.Count)/$($pts.Count)"
if ($miss.Count) { $line += ' | brak: ' + ($miss -join ', ') }
# Ostrzeżenie: usunięte pliki, które miały zostać.
$gone = @($Decoys | Where-Object { -not (Test-Path -LiteralPath (Join-Path $isl $_)) } | ForEach-Object { Split-Path $_ -Leaf })
if ($gone.Count) { $line += ' | uwaga, zniknęło: ' + ($gone -join ', ') }
Write-Output $line
