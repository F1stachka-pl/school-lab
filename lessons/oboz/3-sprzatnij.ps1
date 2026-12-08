# Krok 3: zamyka LibreOffice ucznia (niezapisane zmiany znikają), usuwa z pulpitu Materiały - obóz,
# folder Obóz (każdy o takiej nazwie), plik z zadaniem, quiz, dokumenty lekcji zapisane po Prepare
# w Dokumentach i na pulpicie (plan obozu i zagadka w dowolnym formacie) oraz te pliki z Kosza.
#HEAD
#LIB
$st8 = $null
try { $st8 = Get-Content -LiteralPath $state -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json } catch { }
$since = if ($st8) { ([datetime]$st8.t).ToLocalTime().AddSeconds(-5) } elseif (Test-Path -LiteralPath $task) { (Get-Item -LiteralPath $task).CreationTime.AddMinutes(-1) } else { $null }
foreach ($p in @(Get-Process -IncludeUserName -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match '^soffice' -and $_.UserName -and ($_.UserName -replace '^.*\\', '') -eq $st })) {
  try { Stop-Process -Id $p.Id -Force } catch { }
}
Start-Sleep -Milliseconds 500
$dirs = @(Dirs $desk | Where-Object { Like $_.Name $W.oboz } | ForEach-Object { $_.FullName })
$n = 0
foreach ($p in @($mat, $task, $quiz, (Join-Path $desk 'ZADANIE - obóz.html')) + $dirs) {
  if ($p -and (Test-Path -LiteralPath $p)) { Remove-Item -LiteralPath $p -Recurse -Force -ErrorAction SilentlyContinue; $n++ }
}
$m = 0
if ($since) {
  $riddle = if ($st8) { [string]$st8.riddle } else { '' }
  foreach ($r in @(Student-Roots $hp)) {
    foreach ($f in @(Files $r)) {
      if (-not ($f.CreationTime -ge $since -or $f.LastWriteTime -ge $since)) { continue }
      $ours = (Like $f.Name ($W.plan + @('quiz', 'zagadka'))) -or ($f.Name -like '.~lock*') -or ($riddle -and $f.Length -lt 1MB -and (Sha $f.FullName) -eq $riddle)
      if ($ours) { Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue; $m++ }
    }
  }
}
$k = 0
foreach ($i in @(Get-ChildItem -LiteralPath $bin -Filter '$I*' -Force -ErrorAction SilentlyContinue)) {
  try { $b = [IO.File]::ReadAllBytes($i.FullName); $len = [BitConverter]::ToInt32($b, 24); $p = [Text.Encoding]::Unicode.GetString($b, 28, ($len - 1) * 2) } catch { continue }
  $ours = $p.ToLower().StartsWith($mat.ToLower()) -or @(($p -split '\\') | Where-Object { $_ -and (Like $_ $W.oboz) }).Count
  if ($ours) {
    $r = Join-Path $bin ('$R' + $i.Name.Substring(2))
    if (Test-Path -LiteralPath $r) { Remove-Item -LiteralPath $r -Recurse -Force -ErrorAction SilentlyContinue }
    Remove-Item -LiteralPath $i.FullName -Force -ErrorAction SilentlyContinue; $k++
  }
}
Remove-Item -LiteralPath $state -Force -ErrorAction SilentlyContinue
Write-Output "usunięto: $n na pulpicie, $m w Dokumentach, $k w Koszu"
