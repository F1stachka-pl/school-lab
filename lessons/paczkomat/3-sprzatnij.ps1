# Krok 3: usuwa folder Paczkomat i plik z zadaniem, a z pulpitu: pliki z lekcji, archiwa (też części
# .001, .002… i .exe) z samymi plikami z lekcji i foldery z samymi plikami z lekcji. Inne zostawia.
#HEAD
$Dirs = @('dla babci', 'dane klienta', 'przepis', 'paczkomat') + @($City.Values | ForEach-Object { Norm $_ })
function Ours($f) {
  if ($Mine -contains (Norm $f.Name)) { return $true }
  if ($f.FullName -match '^(.*)\.(00[2-9]|0[1-9]\d)$') { $f = Get-Item -LiteralPath "$($Matches[1]).001" -Force -ErrorAction SilentlyContinue; if (-not $f) { return $false } }
  if ($f.Extension -notmatch '^\.(zip|7z|rar|exe|001|tar|gz)$') { return $false }
  $z = Names $f.FullName $Pass
  $null -ne $z -and $z.Count -and -not @($z | Where-Object { $Mine -notcontains $_ -and $Dirs -notcontains $_ }).Count
}
$n = 0
foreach ($p in $dir, $task) { if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force; $n++ } }
# Najpierw lista, potem usuwanie: części .002… sprawdzamy przez .001.
$del = @(foreach ($x in @(Get-ChildItem -LiteralPath $desk -Force -ErrorAction SilentlyContinue)) {
  if ($x.PSIsContainer) {
    $files = @(Get-ChildItem -LiteralPath $x.FullName -File -Recurse -Force -ErrorAction SilentlyContinue)
    if (-not $files.Count -or @($files | Where-Object { -not (Ours $_) }).Count) { continue }
  } elseif (-not (Ours $x)) { continue }
  $x.FullName
})
foreach ($p in $del) { Remove-Item -LiteralPath $p -Recurse -Force; $n++ }
Write-Output "usunięto z pulpitu: $n"
