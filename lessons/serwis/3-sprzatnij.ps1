# Krok 3: usuwa z pulpitu zadanie, raport, quiz i Materiały - serwis, resztki Super Paska (folder,
# skróty, wpis w Aplikacjach) i przywraca rozmiar tekstu sprzed lekcji (uczeń zobaczy go po
# ponownym zalogowaniu). Kopie raportu i quizu zapisane po Prepare w Dokumentach też usuwa.
#HEAD
#LIB
$st8 = $null
try { $st8 = Get-Content -LiteralPath $state -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json } catch { }
$n = 0
foreach ($p in @($mat, $task, (Join-Path $desk 'ZADANIE - serwis.html'), $report, $quiz, $App, $AppLnk, $AppMenu)) {
  if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force -ErrorAction SilentlyContinue; $n++ }
}
$m = 0
if ($st8) {
  $since = ([datetime]$st8.t).ToLocalTime().AddSeconds(-5)
  foreach ($f in @(Student-Roots $hp | ForEach-Object { Files $_ })) {
    if ($f.Length -lt 2MB -and ($f.LastWriteTime -ge $since -or $f.CreationTime -ge $since) -and (Like $f.Name @('raport', 'serwis', 'quiz', 'oprogramowanie'))) {
      Remove-Item -LiteralPath $f.FullName -Force -ErrorAction SilentlyContinue; $m++
    }
  }
}
$scale = ''
Mount-Hive
try {
  if (Test-Path -LiteralPath $AppKey) { Remove-Item -LiteralPath $AppKey -Recurse -Force; $n++ }
  if ($st8 -and $st8.scale) {
    $k = "$R\Software\Microsoft\Accessibility"
    if ([int]$st8.scale -eq 100) { Remove-ItemProperty -LiteralPath $k -Name TextScaleFactor -ErrorAction SilentlyContinue }
    else { New-ItemProperty -LiteralPath $k -Name TextScaleFactor -Value ([int]$st8.scale) -PropertyType DWord -Force | Out-Null }
    $scale = " | tekst: $($st8.scale)% (po ponownym zalogowaniu)"
  }
} finally { Dismount-Hive }
Remove-Item -LiteralPath $state -Force -ErrorAction SilentlyContinue
Write-Output "usunięto: $n na pulpicie i Super Pasek, $m kopii raportu i quizu$scale"
