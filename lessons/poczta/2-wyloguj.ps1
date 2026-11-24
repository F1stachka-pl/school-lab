# Krok 2, koniec lekcji: uczniowie logują się na swoje konta Google na wspólnych komputerach.
# Zamyka Edge ucznia i usuwa z każdego profilu Edge ciasteczka (zalogowania), otwarte karty
# i zapisane hasła. Następna klasa nie trafi do cudzej poczty.
#HEAD
Get-Process msedge -IncludeUserName -ErrorAction SilentlyContinue | Where-Object { $_.UserName -like "*\$st" } | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 2
$root = Join-Path $hp 'AppData\Local\Microsoft\Edge\User Data'
$n = 0; $prof = 0
foreach ($p in @(Get-ChildItem -LiteralPath $root -Directory -ErrorAction SilentlyContinue | Where-Object { Test-Path (Join-Path $_.FullName 'Preferences') })) {
  $prof++
  foreach ($rel in 'Network\Cookies', 'Network\Cookies-journal', 'Cookies', 'Cookies-journal', 'Login Data', 'Login Data-journal',
                   'Login Data For Account', 'Login Data For Account-journal', 'Sessions', 'Current Session', 'Current Tabs', 'Last Session', 'Last Tabs') {
    $x = Join-Path $p.FullName $rel
    if (Test-Path -LiteralPath $x) { Remove-Item -LiteralPath $x -Recurse -Force -ErrorAction Stop; $n++ }
  }
}
if (Get-Process msedge -IncludeUserName -ErrorAction SilentlyContinue | Where-Object { $_.UserName -like "*\$st" }) { Write-Output 'uwaga: Edge nadal działa' }
Write-Output "wylogowano: profile Edge $prof, usunięto $n plików"
