# Krok 3: usuwa z pulpitu ucznia folder Bałagan i plik z zadaniem, foldery Zdjęcia/Muzyka/Dokumenty
# na pulpicie (tylko gdy nie ma w nich nic poza plikami z lekcji), luźne pliki z lekcji
# oraz z Kosza wszystko, co pochodzi z Bałaganu, i ważne.txt.
#HEAD
$mine = @($Groups.Keys | ForEach-Object { $Groups[$_] }) + $Copies + $Rename + $Binned | ForEach-Object { Norm $_ }
function Ours($f) { $n = Norm $f.Name; ($mine -contains $n) -or ($n -match '^wycieczka(\.jpg)*$') }
$n = 0
foreach ($p in $dir, $task) {
  if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force; $n++ }
}
foreach ($g in $Groups.Keys) {
  $d = Get-ChildItem -LiteralPath $desk -Directory -Force -ErrorAction SilentlyContinue | Where-Object { (Norm $_.Name) -eq (Norm $g) }
  foreach ($x in @($d)) {
    if (-not @(Get-ChildItem -LiteralPath $x.FullName -File -Recurse -Force | Where-Object { -not (Ours $_) }).Count) {
      Remove-Item -LiteralPath $x.FullName -Recurse -Force; $n++
    } else { Write-Output "zostawiam $($x.FullName): są w nim inne pliki" }
  }
}
foreach ($f in @(Get-ChildItem -LiteralPath $desk -File -Force -ErrorAction SilentlyContinue | Where-Object { Ours $_ })) {
  Remove-Item -LiteralPath $f.FullName -Force; $n++
}
$k = 0
foreach ($i in @(Get-ChildItem -LiteralPath $bin -Filter '$I*' -Force -ErrorAction SilentlyContinue)) {
  try { $b = [IO.File]::ReadAllBytes($i.FullName); $len = [BitConverter]::ToInt32($b, 24); $p = [Text.Encoding]::Unicode.GetString($b, 28, ($len - 1) * 2) } catch { continue }
  if ($p.StartsWith($dir + '\') -or $p -eq $dir -or $i.Name -eq '$ILABPRZ.txt') {
    $r = Join-Path $bin ('$R' + $i.Name.Substring(2))
    if (Test-Path -LiteralPath $r) { Remove-Item -LiteralPath $r -Recurse -Force }
    Remove-Item -LiteralPath $i.FullName -Force; $k++
  }
}
Write-Output "usunięto: $n na pulpicie, $k w Koszu"
