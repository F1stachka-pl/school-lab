# Krok 3: wylogowuje ten komputer z Chmury klasy, zamyka Edge ucznia, usuwa z pulpitu Materiały -
# chmura i plik z zadaniem, a z folderów ucznia pobrany plakat i kopie zdjęcia (po odcisku, tylko
# pliki nowe od Prepare). Pliki w chmurze zostają na Macu.
#HEAD
#LIB
$st8 = $null
try { $st8 = Get-Content -LiteralPath $state -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json } catch { }
$out = 0
try { $out = (Cloud '/api/wyloguj-pc' '{}').ok } catch { Write-Output "uwaga: Chmura klasy nie odpowiada, nie wylogowano" }
Get-Process msedge -IncludeUserName -ErrorAction SilentlyContinue | Where-Object { $_.UserName -like "*\$st" } | Stop-Process -Force -ErrorAction SilentlyContinue
$n = 0
foreach ($p in @($mat, $task, (Join-Path $desk 'ZADANIE - chmura.html'))) { if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force -ErrorAction SilentlyContinue; $n++ } }
$m = 0
if ($st8) {
  $from = [DateTimeOffset]::FromUnixTimeSeconds([long]$st8.t).LocalDateTime.AddSeconds(-5)
  $poster = ''
  try { $poster = (Cloud "/api/wynik?since=$([long]$st8.t)").poster } catch { }
  $ours = @([string]$st8.photo, $poster) | Where-Object { $_ }
  foreach ($f in @(Student-Roots $hp | ForEach-Object { Files $_ })) {
    if ($f.Length -lt 5MB -and ($f.LastWriteTime -ge $from -or $f.CreationTime -ge $from) -and ($ours -contains (Sha $f.FullName) -or $f.Name -like 'Plakat - dzie*')) {
      Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue; $m++
    }
  }
}
Remove-Item -LiteralPath $state -Force -ErrorAction SilentlyContinue
Write-Output "wylogowano z chmury: $out | usunięto: $n na pulpicie, $m pobranych plików"
