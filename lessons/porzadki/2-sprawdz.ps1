# Krok 2: sprawdza porządek w folderze Bałagan i liczy punkty (8 zadań). Pokazuje, czego brakuje.
# Foldery Zdjęcia, Muzyka, Dokumenty zalicza w Bałaganie albo na pulpicie. Niczego nie zmienia.
#HEAD
if (-not (Test-Path -LiteralPath $dir)) { Write-Output 'brak folderu Bałagan na pulpicie'; return }
function Find-Folder([string]$want) {
  foreach ($root in $dir, $desk) {
    $d = Get-ChildItem -LiteralPath $root -Directory -Force -ErrorAction SilentlyContinue |
      Where-Object { (Norm $_.Name) -eq (Norm $want) } | Select-Object -First 1
    if ($d) { return $d.FullName }
  }
}
function Names([string]$folder) {
  if (-not $folder) { return @() }
  @(Get-ChildItem -LiteralPath $folder -File -Recurse -Force -ErrorAction SilentlyContinue | ForEach-Object { Norm $_.Name })
}
$found = [ordered]@{}
foreach ($g in $Groups.Keys) { $found[$g] = Find-Folder $g }
$pts = [ordered]@{}
# Nie $found.Values: brak folderu to pusty wynik funkcji, a potok pomija takie wartości (licznik był 0).
$pts['foldery'] = -not @($Groups.Keys | Where-Object { -not $found[$_] }).Count
foreach ($g in $Groups.Keys) {
  $have = Names $found[$g]
  $ok = @($Groups[$g] | Where-Object { $have -contains (Norm $_) }).Count
  $pts["$($g.ToLower()) $ok/$($Groups[$g].Count)"] = $ok -eq $Groups[$g].Count
}
# Pliki na pulpicie i w Bałaganie (bez Kosza: usunięte kopie leżą w Koszu i to jest dobrze).
$everywhere = @(Get-ChildItem -LiteralPath $dir -File -Recurse -Force -ErrorAction SilentlyContinue) +
  @(Get-ChildItem -LiteralPath $desk -File -Force -ErrorAction SilentlyContinue)
$left = @($everywhere | Where-Object { (Norm $_.Name) -like '*kopia*' }).Count
$pts["kopie (zostało $left)"] = $left -eq 0
$pts['zmiana nazwy'] = [bool](@(Names $found['Zdjęcia']) -match '^wycieczka(\.jpg)*$') -and
  -not @($everywhere | Where-Object { $_.Name -eq $Rename }).Count
$pts['kosz'] = @(Names $found['Dokumenty']) -contains (Norm $Binned)
$loose = @(Get-ChildItem -LiteralPath $dir -File -ErrorAction SilentlyContinue).Count
$pts["luźne pliki ($loose)"] = $loose -eq 0
$miss = @($pts.Keys | Where-Object { -not $pts[$_] })
$line = "wynik: $($pts.Count - $miss.Count)/$($pts.Count)"
if ($miss.Count) { $line += ' | brak: ' + ($miss -join ', ') }
Write-Output $line
