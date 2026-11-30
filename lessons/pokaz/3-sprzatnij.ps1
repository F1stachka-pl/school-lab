# Krok 3: zamyka LibreOffice ucznia (niezapisane zmiany znikają) i usuwa z pulpitu folder z materiałami,
# plik z zadaniem, Moja prezentacja*.odp i pliki blokady LibreOffice (.~lock.*#).
#HEAD
Get-Process soffice, soffice.bin -IncludeUserName -ErrorAction SilentlyContinue | Where-Object { $_.UserName -like "*\$st" } | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 1
$n = 0
foreach ($p in $mat, $task) {
  if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force; $n++ }
}
foreach ($i in @(Get-ChildItem -LiteralPath $desk -Force -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -like 'Moja prezentacja*.odp' -or $_.Name -like '.~lock.*' })) {
  Remove-Item -LiteralPath $i.FullName -Force; $n++
}
Write-Output "usunięto: $n"
