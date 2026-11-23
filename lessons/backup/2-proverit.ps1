# Krok 2: gdzie uczeń schował kopie. Pokazuje każdy plik utworzony lub zmieniony od kroku 1
# i każdy nowy pusty folder: [znika] = na tym komputerze (awaria to zabierze),
# [zostaje] = na pendrivie. Niczego nie zmienia.
#HEAD
#TIME
#SCAN
$usb = @(Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=2' | ForEach-Object { & $files @(& $tree ($_.DeviceID + '\')) })
$shown = @($items | Where-Object { $_.Name -notlike '$R*' })
# Nowe foldery bez żadnego pliku w środku (sama nazwa folderu też może być schowkiem).
$empty = @($folders | Where-Object { -not @(Get-ChildItem -LiteralPath $_.FullName -Recurse -File -Force -ErrorAction SilentlyContinue).Count })
Write-Output "plików: $($shown.Count) | pustych folderów: $($empty.Count) | na pendrivie (zostaje): $($usb.Count)"
foreach ($i in $shown) {
  $p = $i.FullName
  if ($i.Name -like '$I*') {   # w koszu: oryginalna ścieżka z pliku $I
    try { $b = [IO.File]::ReadAllBytes($p); $n = [BitConverter]::ToInt32($b, 24); $p = 'kosz: ' + [Text.Encoding]::Unicode.GetString($b, 28, ($n - 1) * 2) } catch { $p = 'kosz: ?' }
  }
  elseif ($p -match 'MicrosoftStickyNotes') { $p = 'Sticky Notes (notatka): ' + $i.Name }
  elseif ($p -match '\\Code\\(Backups|User\\History)\\') { $p = 'VS Code (niezapisana karta lub historia): ' + $i.Name }
  elseif ($p -match '\\Notepad\+\+\\backup\\') { $p = 'Notepad++ (niezapisana karta): ' + $i.Name }
  Write-Output ('  [znika]   {0} ({1:HH:mm})' -f $p, $i.LastWriteTime)
}
foreach ($d in $empty) { Write-Output ('  [znika]   folder: {0}' -f $d.FullName) }
foreach ($u in $usb) { Write-Output ('  [zostaje] {0} ({1:HH:mm})' -f $u.FullName, $u.LastWriteTime) }
