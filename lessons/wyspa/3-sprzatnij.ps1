# Krok 3: usuwa z pulpitu ucznia Wyspę skarbów, Mój skarbiec, plik z zadaniem, skróty z lekcji
# (do folderów wyspy i do Painta, utworzone po Prepare) oraz z Kosza wszystko, co pochodzi z wyspy i skarbca.
#HEAD
$since = if (Test-Path -LiteralPath $task) { (Get-Item -LiteralPath $task).CreationTime } else { $null }
$n = 0
foreach ($s in @(Shortcuts)) {
  $t = Norm $s.Target
  $ours = $t -and ($t.StartsWith((Norm $isl)) -or $t -like '*moj skarbiec*')
  $paint = $t -and (Norm (Split-Path $s.Target -Leaf)) -eq 'mspaint.exe' -and $since -and $s.File.CreationTime -ge $since
  if ($ours -or $paint) { Remove-Item -LiteralPath $s.File.FullName -Force; $n++ }
}
$vaults = @(Get-ChildItem -LiteralPath $desk -Directory -Force -ErrorAction SilentlyContinue | Where-Object { (Norm $_.Name) -eq 'moj skarbiec' })
foreach ($p in @($isl, $task) + @($vaults | ForEach-Object { $_.FullName })) {
  if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force; $n++ }
}
# Kosz: para $I (skąd usunięto) + $R (treść). Usuwamy to, co pochodzi z wyspy albo ze skarbca.
$k = 0
foreach ($i in @(Get-ChildItem -LiteralPath $bin -Filter '$I*' -Force -ErrorAction SilentlyContinue)) {
  try { $b = [IO.File]::ReadAllBytes($i.FullName); $len = [BitConverter]::ToInt32($b, 24); $p = [Text.Encoding]::Unicode.GetString($b, 28, ($len - 1) * 2) } catch { continue }
  $np = Norm $p
  if ($np.StartsWith((Norm $isl)) -or $np.StartsWith((Norm (Join-Path $desk 'Mój skarbiec')))) {
    $r = Join-Path $bin ('$R' + $i.Name.Substring(2))
    if (Test-Path -LiteralPath $r) { Remove-Item -LiteralPath $r -Recurse -Force }
    Remove-Item -LiteralPath $i.FullName -Force; $k++
  }
}
Write-Output "usunięto: $n na pulpicie, $k w Koszu"
