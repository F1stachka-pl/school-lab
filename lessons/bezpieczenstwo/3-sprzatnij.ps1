# Krok 3: zamyka fałszywe ostrzeżenie i LibreOffice ucznia, usuwa pliki lekcji z pulpitu, Pobranych,
# Dokumentów i Kosza, usuwa wpis z autostartu i przywraca ustawienia Eksploratora z Prepare.
#HEAD
$msg = @()
foreach ($p in @(Get-CimInstance Win32_Process -Filter "Name='notepad.exe' OR Name='soffice.bin' OR Name='soffice.exe'")) {
  if ((Invoke-CimMethod -InputObject $p -MethodName GetOwner).User -ne $st) { continue }
  if ($p.Name -eq 'notepad.exe' -and $p.CommandLine -notlike '*UWAGA.txt*') { continue }
  Stop-Process -Id $p.ProcessId -Force -ErrorAction SilentlyContinue
}
Start-Sleep -Seconds 1
$n = 0
$lock = @(foreach ($d in $desk, $docs) { Get-ChildItem -LiteralPath $d -File -Force -Filter '.~lock.*' -ErrorAction SilentlyContinue }) |
  Where-Object { (Norm $_.Name) -like '.~lock.dane uczniow*' }
foreach ($p in @($task, $pass, $inv, $spy, $noteDir) + @(Data-Files | ForEach-Object { $_.FullName }) + @($lock | ForEach-Object { $_.FullName })) {
  if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force; $n++ }
}
$k = 0
foreach ($x in @(Bin-Items | Where-Object { Ours-InBin $_ })) {
  Remove-Item -LiteralPath $x.R, $x.I -Recurse -Force -ErrorAction SilentlyContinue; $k++
}
$msg += "usunięto: $n plików i folderów, $k w Koszu"

Mount-Hive
try {
  Remove-ItemProperty -LiteralPath "$R\$RunKey" -Name $RunName -ErrorAction SilentlyContinue
  Remove-ItemProperty -LiteralPath "$R\$ApprKey" -Name $RunName -ErrorAction SilentlyContinue
  if (Test-Path $snapF) {
    # Najpierw do zmiennej: w PowerShell 5.1 ConvertFrom-Json oddaje całą tablicę jako jeden obiekt.
    $list = Get-Content $snapF -Raw | ConvertFrom-Json
    foreach ($x in $list) {
      if ($null -eq $x.v) { Remove-ItemProperty -LiteralPath "$R\$AdvKey" -Name $x.n -ErrorAction SilentlyContinue }
      else { New-ItemProperty -LiteralPath "$R\$AdvKey" -Name $x.n -PropertyType DWord -Value ([int]$x.v) -Force | Out-Null }
    }
    Remove-Item $snapF -Force
    $msg += 'autostart usunięty, ustawienia Eksploratora przywrócone'
  } else { $msg += 'autostart usunięty; brak zapisu z Prepare: ustawień Eksploratora nie przywracam' }
} finally { Dismount-Hive }
$msg | ForEach-Object { Write-Output $_ }
