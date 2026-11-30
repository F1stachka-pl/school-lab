# Krok 2: liczy punkty: 3 zadania z plikami (rozpakowanie, spakowanie Projektu, spakowanie plików
# z Kompresji) i 12 odpowiedzi (razem 15). Szuka na całym pulpicie. Niczego nie zmienia.
#HEAD
if (-not (Test-Path -LiteralPath $dir)) { Write-Output 'brak folderu Archiwa: najpierw Prepare'; return }
# Kod z sejfu: całe słowo. Reszta: pierwsza litera (t = TAK, n = NIE).
$Key = @{ 1 = 'pingwin'; 2 = 'a'; 3 = 'b'; 4 = 'a'; 5 = 'c'; 6 = 'e'; 7 = 'd'; 8 = 'b'; 9 = 't'; 10 = 'n'; 11 = 'n'; 12 = 't' }
$all = @(Get-ChildItem -LiteralPath $desk -File -Recurse -Force -ErrorAction SilentlyContinue)
$names = @($all | ForEach-Object { Norm $_.Name })
# Zip-Names oddaje listę jako jeden obiekt: rozwijamy ją, żeby -contains działało na nazwach.
$zipped = @(foreach ($f in @($all | Where-Object { $_.Extension -eq '.zip' -and $Doll -notcontains $_.Name })) { foreach ($n in @(Zip-Names $f.FullName)) { $n } })
$pts = [ordered]@{}
$ok = @($Trip | Where-Object { $names -contains (Norm $_) }).Count
$pts["rozpakowanie $ok/3"] = $ok -eq 3
$ok = @($Proj | Where-Object { $zipped -contains (Norm $_) }).Count
$pts["spakowanie Projektu $ok/3"] = $ok -eq 3
$ok = @($Comp | Where-Object { $zipped -contains (Norm $_) }).Count
$pts["kompresja $ok/3"] = $ok -eq 3
$fix = @($pts.Keys | Where-Object { -not $pts[$_] })

# Numer pytania, a pierwsza linia ze znakiem = po nim niesie odpowiedź.
$ans = @{}
if (Test-Path -LiteralPath $task) {
  $on = $false; $q = 0
  foreach ($l in [IO.File]::ReadAllLines($task)) {
    if ((Norm $l) -like 'czesc 2*') { $on = $true }
    if (-not $on) { continue }
    if ($l -match '^\s*(\d{1,2})\.\s') { $q = [int]$Matches[1] }
    if ($q -and $l -match '=([^=]*)$') {
      if (-not $ans.ContainsKey($q)) { $ans[$q] = (Norm $Matches[1]) -replace '[^a-z]', '' }
      $q = 0
    }
  }
}
# Pytania 4-8: uczniowie często wpisują nazwę formatu zamiast litery („zip”, „7z”, „.rar”).
$Fmt = @{ 'zip' = 'a'; 'rar' = 'b'; 'z' = 'c'; 'targz' = 'd'; 'tar' = 'd'; 'gz' = 'd'; 'iso' = 'e' }
$bad = @(foreach ($k in 1..12) {
  $a = [string]$ans[$k]
  if ($k -ge 4 -and $k -le 8 -and $Fmt.ContainsKey($a)) { $a = $Fmt[$a] }
  if ($k -eq 1) { if ($a -ne $Key[1]) { $k } } elseif (-not $a -or $a[0] -ne $Key[$k]) { $k }
})
$line = "wynik: $(15 - $fix.Count - $bad.Count)/15 | zadania $(3 - $fix.Count)/3, odpowiedzi $(12 - $bad.Count)/12"
if (-not (Test-Path -LiteralPath $task)) { $line += ' | brak pliku ZADANIE' }
if ($fix.Count) { $line += ' | brak: ' + ($fix -join ', ') }
if ($bad.Count) { $line += ' | złe odpowiedzi: ' + ($bad -join ', ') }
Write-Output $line
