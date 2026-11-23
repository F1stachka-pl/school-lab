# Krok 3: „awaria” = komputer padł. Zamyka wszystkie programy ucznia (niezapisane znika),
# czyści schowek i zabiera WSZYSTKO, co uczeń utworzył lub zmienił od kroku 1 na tym
# komputerze, gdziekolwiek to schował (profil, AppData, C:\, ProgramData, Windows\Temp, inne
# dyski, kosz, notatki Sticky Notes), razem z nowymi folderami.
# Przetrwa tylko to, co jest poza komputerem: pendrive, internet.
# Nie usuwa: przenosi tam, gdzie uczeń nie sięgnie; krok 4 przywraca.
#HEAD
#TIME
$udir = 'C:\ProgramData\labctl-user'
$done = "$udir\out\lesson-done.txt"
if ((Get-CimInstance Win32_ComputerSystem).UserName -and (Test-Path "$udir\out")) {
  # W sesji ucznia: zamknąć każdy program, który ma okno (programy w tle, np. touchpad,
  # zostają), i wyczyścić schowek. Plik w ProgramData, nie polecenie: działa też przy
  # zablokowanej instalacji programów.
  Remove-Item $done -Force -ErrorAction SilentlyContinue
  $code = @'
$keep = 'explorer', 'ShellExperienceHost', 'StartMenuExperienceHost', 'SearchUI', 'SearchApp', 'TextInputHost', 'LockApp'
foreach ($p in Get-Process) {
  try {
    if ($p.MainWindowHandle -eq 0 -or $p.Id -eq $PID -or $keep -contains $p.ProcessName) { continue }
    if ('powershell', 'wscript' -contains $p.ProcessName -and -not $p.MainWindowTitle) { continue }
    Stop-Process -Id $p.Id -Force -ErrorAction Stop
  } catch { }
}
try { Set-Clipboard -Value ' ' } catch { }
Set-Content -LiteralPath 'C:\ProgramData\labctl-user\out\lesson-done.txt' -Value 'ok'
'@
  [IO.File]::WriteAllText("$udir\lesson-end.ps1", $code, [Text.Encoding]::ASCII)
  $tn = 'labctl-lesson-end'
  $pr = New-ScheduledTaskPrincipal -GroupId ((New-Object Security.Principal.SecurityIdentifier 'S-1-5-32-545').Translate([Security.Principal.NTAccount]).Value) -RunLevel Limited
  $ac = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$udir\lesson-end.ps1`""
  Register-ScheduledTask -TaskName $tn -Principal $pr -Action $ac -Force | Out-Null
  Start-ScheduledTask -TaskName $tn
  for ($i = 0; $i -lt 120 -and -not (Test-Path $done); $i++) { Start-Sleep -Milliseconds 250 }
  if (-not (Test-Path $done)) { Write-Output 'uwaga: sesja ucznia nie odpowiedziała, okna i schowek mogły zostać' }
  # Nie Unregister-ScheduledTask: gdy zadanie jeszcze działa, pyta „zatrzymać?”, a w sesji SSH
  # nie ma konsoli („Access is denied ... console output buffer”) i awaria się przerywała.
  # schtasks /f nigdy nie pyta. Błąd sprzątania nie może przerwać awarii.
  & schtasks.exe /end /tn $tn 2>&1 | Out-Null
  & schtasks.exe /delete /tn $tn /f 2>&1 | Out-Null
  if ($LASTEXITCODE) { Write-Output "uwaga: zadanie $tn zostało" }
}
# Edytory i notatki także stąd: na wypadek, gdyby sesja nie odpowiedziała, i dla programów bez okna.
Get-Process notepad, wordpad, write, winword, soffice*, notepad++, Code, mspaint, Microsoft.Notes -IncludeUserName -ErrorAction SilentlyContinue |
  Where-Object { $_.UserName -like "*\$st" } | Stop-Process -Force -ErrorAction SilentlyContinue
Start-Sleep -Seconds 1
#SCAN
# Schowek „awarii”: krótkie nazwy (numer) i spis, skąd co zabrano. Długie ścieżki ucznia
# nie przeszkadzają, a losowa końcówka nazwy folderu nie da się zgadnąć.
$trash = 'C:\ProgramData\labctl\lesson-trash\' + (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N').Substring(0, 8)
[void][IO.Directory]::CreateDirectory($trash)
$man = "$trash\manifest.tsv"
$utf8 = New-Object Text.UTF8Encoding $false
$n = 0; $bad = 0; $id = 0
foreach ($it in $items) {
  $p = $it.FullName
  if (-not (Test-Path -LiteralPath $p)) { continue }
  $id++
  [IO.File]::AppendAllText($man, "F`t$id`t$p`r`n", $utf8)   # najpierw wpis, potem ruch
  try { Move-Item -LiteralPath $p -Destination "$trash\$id" -Force -ErrorAction Stop; $n++ }
  catch { $bad++; Write-Output "nie udało się: $p ($($_.Exception.Message))" }
}
# Nowe foldery: od najgłębszych; puste znikają, krok 4 odtworzy je ze spisu.
$k = 0
foreach ($d in @($folders | Sort-Object { $_.FullName.Length } -Descending)) {
  $p = $d.FullName
  if (-not (Test-Path -LiteralPath $p)) { continue }
  if (@(Get-ChildItem -LiteralPath $p -Force -ErrorAction SilentlyContinue).Count) { continue }
  [IO.File]::AppendAllText($man, "D`t`t$p`r`n", $utf8)
  try { Remove-Item -LiteralPath $p -Force -ErrorAction Stop; $k++ } catch { }
}
if (-not (Test-Path -LiteralPath $man)) { Remove-Item -LiteralPath $trash -Force -ErrorAction SilentlyContinue }
Write-Output "zabrano plików: $n, folderów: $k"
if ($bad) { throw "nie zabrano: $bad" }
