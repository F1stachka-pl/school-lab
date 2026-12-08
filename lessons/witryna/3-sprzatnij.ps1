# Krok 3: zamyka VS Code ucznia, usuwa folder „Witryna” i plik z zadaniem, a ustawienia VS Code
# usuwa tylko wtedy, gdy założył je Prepare.
#HEAD
foreach ($p in @(Get-CimInstance Win32_Process -Filter "Name='Code.exe'")) {
  if ((Invoke-CimMethod -InputObject $p -MethodName GetOwner -ErrorAction SilentlyContinue).User -eq $st) { Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue }
}
Start-Sleep -Seconds 1
$n = 0
foreach ($p in $site, $task) { if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force; $n++ } }
$msg = "usunięto z pulpitu: $n"
if (Test-Path $mark) {
  Remove-Item -LiteralPath $vsSet -Force -ErrorAction SilentlyContinue
  Remove-Item $mark -Force
  $msg += ', ustawienia VS Code z lekcji usunięte'
}
Write-Output $msg
