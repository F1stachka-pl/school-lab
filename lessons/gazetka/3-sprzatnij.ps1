# Krok 3: usuwa z pulpitu ucznia Skrzynkę redakcji, Gazetkę (każdy folder o takiej nazwie), plik
# z zadaniem, quiz, skróty do Kalkulatora utworzone po Prepare, pliki lekcji zapisane po Prepare
# w Dokumentach i Obrazach (logo, ogłoszenie, koszt, quiz, obrazki ze Skrzynki) oraz z Kosza
# wszystko, co pochodzi ze Skrzynki i z Gazetki.
#HEAD
#LIB
$st8 = $null
try { $st8 = Get-Content -LiteralPath $state -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json } catch { }
$since = if ($st8) { ([datetime]$st8.t).ToLocalTime().AddSeconds(-5) } elseif (Test-Path -LiteralPath $task) { (Get-Item -LiteralPath $task).CreationTime.AddMinutes(-1) } else { $null }
$pics = @(); if ($st8) { $pics = @($st8.pics.PSObject.Properties | ForEach-Object { $_.Name }) }
$gazs = @(Dirs $desk | Where-Object { Like $_.Name $W.gazetka } | ForEach-Object { $_.FullName })
$n = 0
foreach ($s in @(Shortcuts-In $desk)) {
  $t = [string]$s.Target
  $ours = $t -and ($t.ToLower().StartsWith($box.ToLower()) -or @($gazs | Where-Object { $t.ToLower().StartsWith($_.ToLower()) }).Count)
  $leaf = if ($t) { Split-Path $t -Leaf } else { '' }
  $calc = $leaf -match '^(calc|calculator|win32calc)\.exe$' -or $s.Args -match 'Calculator' -or (Like $s.File.Name $W.calc)
  if ($ours -or ($calc -and $since -and $s.File.CreationTime -ge $since)) { Remove-Item -LiteralPath $s.File.FullName -Force -ErrorAction SilentlyContinue; $n++ }
}
foreach ($p in @($box, $task, $quiz, (Join-Path $desk 'ZADANIE - gazetka.html')) + $gazs) {
  if ($p -and (Test-Path -LiteralPath $p)) { Remove-Item -LiteralPath $p -Recurse -Force -ErrorAction SilentlyContinue; $n++ }
}
# Pliki lekcji zapisane poza Gazetką (Paint i Notatnik zapisują w Obrazach i Dokumentach).
$m = 0
if ($since) {
  $names = @($W.logo + $W.ad + $W.cost + $W.tree + @('quiz'))
  foreach ($r in @(Student-Roots $hp)) {
    foreach ($f in @(Files $r)) {
      $ours = $f.Length -lt 10MB -and ($pics -contains (Sha $f.FullName))   # obrazek ze Skrzynki, także po zmianie nazwy
      $new = $f.CreationTime -ge $since -or $f.LastWriteTime -ge $since
      if ($ours -or ($new -and (Like $f.Name $names))) { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue; $m++ }
    }
  }
}
# Kosz: para $I (skąd usunięto) + $R (treść). Usuwamy to, co pochodzi ze Skrzynki albo z Gazetki.
$k = 0
foreach ($i in @(Get-ChildItem -LiteralPath $bin -Filter '$I*' -Force -ErrorAction SilentlyContinue)) {
  try { $b = [IO.File]::ReadAllBytes($i.FullName); $len = [BitConverter]::ToInt32($b, 24); $p = [Text.Encoding]::Unicode.GetString($b, 28, ($len - 1) * 2) } catch { continue }
  $ours = $p.ToLower().StartsWith($box.ToLower()) -or @(($p -split '\\') | Where-Object { $_ -and (Like $_ $W.gazetka) }).Count
  if ($ours) {
    $r = Join-Path $bin ('$R' + $i.Name.Substring(2))
    if (Test-Path -LiteralPath $r) { Remove-Item -LiteralPath $r -Recurse -Force -ErrorAction SilentlyContinue }
    Remove-Item -LiteralPath $i.FullName -Force -ErrorAction SilentlyContinue; $k++
  }
}
Remove-Item -LiteralPath $state -Force -ErrorAction SilentlyContinue
Write-Output "usunięto: $n na pulpicie, $m w Dokumentach i Obrazach, $k w Koszu"
