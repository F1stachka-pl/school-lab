# Krok 3: usuwa folder Archiwa i plik z zadaniem, a z pulpitu: pliki z lekcji, archiwa ZIP z samymi
# plikami z lekcji i foldery z samymi plikami z lekcji (np. rozpakowana wycieczka). Inne zostawia.
#HEAD
function Ours($f) {
  if ($Mine -contains (Norm $f.Name)) { return $true }
  if ($f.Extension -ne '.zip') { return $false }
  $z = Zip-Names $f.FullName
  $null -ne $z -and $z.Count -and -not @($z | Where-Object { $Mine -notcontains $_ }).Count
}
$n = 0
foreach ($p in $dir, $task) { if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force; $n++ } }
foreach ($x in @(Get-ChildItem -LiteralPath $desk -Force -ErrorAction SilentlyContinue)) {
  if ($x.PSIsContainer) {
    $files = @(Get-ChildItem -LiteralPath $x.FullName -File -Recurse -Force -ErrorAction SilentlyContinue)
    if (-not $files.Count -or @($files | Where-Object { -not (Ours $_) }).Count) { continue }
  } elseif (-not (Ours $x)) { continue }
  Remove-Item -LiteralPath $x.FullName -Recurse -Force; $n++
}
Write-Output "usunięto z pulpitu: $n"
