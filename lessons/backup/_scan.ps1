# Wspólne dla kroków 2 i 3. Wynik:
#   $items    pliki, które uczeń utworzył lub zmienił od kroku 1 NA TYM KOMPUTERZE (bez pendrive'ów)
#   $folders  foldery utworzone od kroku 1 (profil i miejsca wspólne)
$junk = 'desktop.ini', 'thumbs.db', 'pagefile.sys', 'swapfile.sys', 'hiberfil.sys'
$dirs = { param($p) Get-ChildItem -LiteralPath $p -Directory -Force -ErrorAction SilentlyContinue | Where-Object { -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) } }
$own = { param($i) try { (Get-Acl -LiteralPath $i.FullName -ErrorAction Stop).Owner -like "*\$st" } catch { $false } }
# Wszystko pod podanymi folderami. -LiteralPath: nawiasy [ ] w nazwie to nie wzorzec.
# Pusta lista = Get-ChildItem przeszukałby bieżący folder: nigdy.
$tree = { param($r)
  $r = @($r | Where-Object { $_ -and (Test-Path -LiteralPath $_) })
  if ($r.Count) {
    Get-ChildItem -LiteralPath $r -Recurse -Force -ErrorAction SilentlyContinue |
      Where-Object { $junk -notcontains $_.Name -and $_.FullName -notlike '*\System Volume Information\*' }
  }
}
$files = { param($list) $list | Where-Object { -not $_.PSIsContainer -and ($_.CreationTimeUtc -ge $t0 -or $_.LastWriteTimeUtc -ge $t0) } }
# Folder jest nowy, gdy został UTWORZONY po kroku 1 (czas zmiany folderu rośnie przy każdym
# nowym pliku w nim, np. C:\Windows).
$made = { param($list) $list | Where-Object { $_.PSIsContainer -and $_.CreationTimeUtc -ge $t0 -and -not ($_.Attributes -band [IO.FileAttributes]::ReparsePoint) } }

# Profil ucznia. Osobno (jak AppData, niżej): AppData i foldery programów z kropką, które
# były już przed lekcją (.vscode itp.). Folder z kropką utworzony na lekcji to schowek ucznia.
$pdirs = @(& $dirs $hp)
$appdirs = @($pdirs | Where-Object { $_.Name -eq 'AppData' -or ($_.Name.StartsWith('.') -and $_.CreationTimeUtc -lt $t0) })
$roots = @($pdirs | Where-Object { $appdirs -notcontains $_ })
# Pliki wprost w folderze użytkownika (bez plików rejestru NTUSER i plików programów z kropką).
$top = @(Get-ChildItem -LiteralPath $hp -File -Force -ErrorAction SilentlyContinue | Where-Object { $_.Name -notlike 'ntuser*' -and -not $_.Name.StartsWith('.') })
$all = @($roots) + $top + @(& $tree @($roots | ForEach-Object { $_.FullName }))
$items = @(& $files $all)
$folders = @(& $made $all)

# Miejsca wspólne: tylko to, co należy do ucznia. Foldery na C:\ (bez systemowych),
# ProgramData (bez Microsoft i agenta), Public, Windows\Temp, inne dyski.
$sys = 'Windows', 'Program Files', 'Program Files (x86)', 'ProgramData', 'Users', '$Recycle.Bin',
  'System Volume Information', 'Recovery', 'PerfLogs', '$WinREAgent', 'Config.Msi', 'MSOCache'
$croots = @(& $dirs 'C:\' | Where-Object { $sys -notcontains $_.Name }) +
  @(& $dirs 'C:\ProgramData' | Where-Object { $_.Name -notlike 'labctl*' -and $_.Name -notlike 'Microsoft*' -and 'Package Cache', 'Packages', 'ssh' -notcontains $_.Name })
$cpaths = @('C:\Users\Public', 'C:\Windows\Temp') + @($croots | ForEach-Object { $_.FullName }) +
  @(Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3 AND DeviceID<>'C:'" | ForEach-Object { $_.DeviceID + '\' })
$all = @($croots) + @(Get-ChildItem -LiteralPath 'C:\ProgramData' -File -Force -ErrorAction SilentlyContinue) + @(& $tree $cpaths)
$items += @(& $files $all | Where-Object { & $own $_ })
$folders += @(& $made $all | Where-Object { & $own $_ })

# AppData i stare foldery z kropką: tylko to, co wygląda na pracę ucznia (reszta to pliki
# programów):
#  - tekst trzymany przez programy: Sticky Notes, niezapisane karty VS Code i Notepad++,
#  - pliki z nazwą lekcji i dokładne kopie plików znalezionych wyżej (dowolna nazwa),
#  - w AppData także dokumenty, archiwa i obrazy.
$store = '\\Packages\\Microsoft\.MicrosoftStickyNotes_[^\\]+\\LocalState\\plum\.sqlite|\\Code\\(Backups|User\\History)\\|\\Notepad\+\+\\backup\\'
$churn = '\\(User Data|Packages|INetCache|Microsoft\\Windows|Microsoft\\Edge|Code|Mozilla|CrashDumps|D3DSCache)\\'
$doc = '^\.(txt|rtf|docx?|odt|pdf|zip|7z|rar|png|jpe?g|bmp|gif|html?|md|csv|xlsx?|ods|pptx?|odp|asd|wbk|bak)$'
$seed = @{}   # rozmiar -> ścieżki plików już znalezionych
foreach ($s in $items) {
  if ($s.Length -gt 0 -and $s.Length -le 5MB) { $k = [string]$s.Length; $seed[$k] = @($seed[$k] | Where-Object { $_ }) + $s.FullName }
}
$sha = { param($p) try { (Get-FileHash -LiteralPath $p -ErrorAction Stop).Hash } catch { '' } }
$copy = { param($f)
  $k = [string]$f.Length
  if (-not $seed.ContainsKey($k)) { return $false }
  $h = & $sha $f.FullName
  [bool]($h -and @($seed[$k] | Where-Object { (& $sha $_) -eq $h }).Count)
}
$ad = (Join-Path $hp 'AppData') + '\'
if ($appdirs.Count) {
  $items += @(Get-ChildItem -LiteralPath @($appdirs | ForEach-Object { $_.FullName }) -Recurse -File -Force -ErrorAction SilentlyContinue |
    Where-Object { $_.CreationTimeUtc -ge $t0 -or $_.LastWriteTimeUtc -ge $t0 } |
    Where-Object {
      $_.FullName -match $store -or ($_.FullName -notmatch $churn -and ($_.Name -like "*$Lesson*" -or
        ($_.Extension -match $doc -and $_.FullName.StartsWith($ad, [StringComparison]::OrdinalIgnoreCase)) -or (& $copy $_)))
    })
}

# Kosz ucznia: $I (opis) + $R (plik lub folder).
$rb = "C:\`$Recycle.Bin\$sid"
foreach ($i in @(Get-ChildItem -LiteralPath $rb -Force -Filter '$I*' -ErrorAction SilentlyContinue | Where-Object { $_.CreationTimeUtc -ge $t0 -or $_.LastWriteTimeUtc -ge $t0 })) {
  $items += $i
  $r = Join-Path $rb ('$R' + $i.Name.Substring(2))
  if (Test-Path -LiteralPath $r) { $items += Get-Item -LiteralPath $r -Force }
}
$items = @($items | Sort-Object FullName -Unique)
$folders = @($folders | Sort-Object FullName -Unique)
