# Krok 2: sprawdza 8 zadań z Gazetki i quiz (6 pytań). Niczego nie zmienia.
# Wybacza: literówki i brak polskich znaków w nazwach, cyrylicę, podwójne rozszerzenia, plik
# zapisany w innym folderze (Dokumenty, Obrazy, pulpit), skopiowanie zamiast przeniesienia,
# odpowiedź w quizie małą literą, cyrylicą, słowem albo w jednej linii („1B 2A 3C”).
# Takie rzeczy dają punkt i trafiają do „uwagi”, żeby nauczyciel je widział.
# Panel liczy z linii „wynik: X/8 | quiz: Y/6” ocenę ucznia zalogowanego na tym komputerze.
#HEAD
#LIB
$st8 = $null
try { $st8 = Get-Content -LiteralPath $state -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json } catch { }
if (-not $st8 -and -not (Test-Path -LiteralPath $box)) { Write-Output 'brak lekcji na tym komputerze (najpierw Prepare)'; return }
$since = if ($st8) { ([datetime]$st8.t).ToLocalTime().AddSeconds(-5) } elseif (Test-Path -LiteralPath $task) { (Get-Item -LiteralPath $task).CreationTime.AddMinutes(-1) } else { (Get-Date).AddHours(-2) }
$picHash = @{}; $decHash = @{}; $adHash = @()
if ($st8) {
  foreach ($p in $st8.pics.PSObject.Properties) { $picHash[$p.Name] = $p.Value }
  foreach ($p in $st8.decoys.PSObject.Properties) { $decHash[$p.Name] = $p.Value }
  $adHash = @($st8.ads)
}
$notes = New-Object Collections.ArrayList
function Note([string]$t) { if (-not $notes.Contains($t)) { [void]$notes.Add($t) } }

# Wszystkie pliki ucznia (pulpit, Dokumenty, Obrazy, Pobrane) z odciskiem dla małych plików.
$roots = @(Student-Roots $hp)
$all = @($roots | ForEach-Object { Files $_ } | Sort-Object FullName -Unique)
$hash = @{}
$hashExt = $ImageExt + @('.txt', '.wav', '.rtf', '')
foreach ($f in $all) {
  if ($f.Length -gt 0 -and $f.Length -lt 10MB -and ($hashExt -contains $f.Extension.ToLower() -or $f.Extension -notmatch '^\.[A-Za-z]{2,4}$')) { $hash[$f.FullName] = Sha $f.FullName }
}
$sys = @($task, $quiz) | ForEach-Object { $_.ToLower() }
function Is-Ours($f) {
  $h = $hash[$f.FullName]
  ($h -and ($picHash.ContainsKey($h) -or $decHash.ContainsKey($h) -or $adHash -contains $h)) -or ($sys -contains $f.FullName.ToLower()) -or
    (Like $f.Name @((Base-Name $Letter))) -or ((Base-Name $f.Name) -eq 'wywiad')
}
function Is-New($f) { $f.LastWriteTime -ge $since -or $f.CreationTime -ge $since }
function Under([string]$path, [string]$dir) { $dir -and $path.ToLower().StartsWith($dir.TrimEnd('\').ToLower() + '\') }
# Gdzie leży plik, po polsku, do uwag.
function Where-Is($f) {
  $p = $f.FullName
  if (Under $p $gaz) { return '' }
  if (Under $p $box) { return 'w Skrzynce' }
  foreach ($r in @(@('Desktop', 'na pulpicie'), @('Documents', 'w Dokumentach'), @('Pictures', 'w Obrazach'), @('Downloads', 'w Pobranych'))) {
    if (Under $p (Join-Path $hp $r[0])) { return $r[1] }
  }
  'gdzie indziej'
}
$textExt = @('.txt', '.rtf', '.doc', '.docx', '.odt', '')
function Is-Text($f) { $textExt -contains $f.Extension.ToLower() -or $f.Extension -notmatch '^\.[A-Za-z]{2,4}$' }

$pts = [ordered]@{}

# 1: folder Gazetka. Najpierw na pulpicie, potem gdziekolwiek (np. w Skrzynce, w Dokumentach).
$gaz = $null
$cand = @($roots | ForEach-Object { Dirs $_ } | Where-Object { Like $_.Name $W.gazetka })
if ($cand.Count) {
  $top = @($cand | Where-Object { $_.Parent.FullName -eq $desk })
  $gaz = (@($(if ($top.Count) { $top } else { $cand }) | Sort-Object { @(Files $_.FullName).Count } -Descending)[0]).FullName
  if ((Split-Path $gaz) -ne $desk) { Note ('folder Gazetka ' + (Where-Is ([pscustomobject]@{ FullName = $gaz }))) }
  if ((Split-Path $gaz -Leaf) -ne 'Gazetka') { Note ('nazwa folderu: ' + (Split-Path $gaz -Leaf)) }
}
$pts['1 Gazetka'] = [bool]$gaz
$inGaz = @($all | Where-Object { Under $_.FullName $gaz })
# Kandydaci na pliki ucznia: w Gazetce albo nowe (po Prepare) gdziekolwiek, bez plików od Prepare.
$mine = @($all | Where-Object { -not (Is-Ours $_) -and ((Under $_.FullName $gaz) -or (Is-New $_)) -and -not ((Under $_.FullName $box) -and -not (Is-New $_)) })

# 2: logo: nowy obrazek z rysunkiem (nie jeden kolor). Najlepiej o nazwie logo, w Gazetce.
$pts['2 logo'] = Try-Point {
  $imgs = @($mine | Where-Object { $ImageExt -contains $_.Extension.ToLower() })
  $named = @($imgs | Where-Object { Like $_.Name $W.logo })
  $order = @($named | Where-Object { Under $_.FullName $gaz }) + @($named) + @($imgs | Where-Object { Under $_.FullName $gaz }) + @($imgs)
  $empty = $false
  foreach ($f in $order) {
    if (Has-Drawing $f.FullName) {
      if (-not (Like $f.Name $W.logo)) { Note ('logo: nazwa ' + $f.Name) }
      $w = Where-Is $f; if ($w) { Note "logo $w" }
      return $true
    }
    $empty = $true
  }
  if ($empty) { Note 'logo: pusty obrazek' }
  $false
}

# 3: ogłoszenie: tekst z miejscem (Kraków) i datą (12 grudnia). Najpierw plik o nazwie ogłoszenie.
$texts = @($mine | Where-Object { (Is-Text $_) -and $_.Length -lt 2MB })
$pts['3 ogłoszenie'] = Try-Point {
  $named = @($texts | Where-Object { Like $_.Name $W.ad })
  $half = ''
  foreach ($f in @($named) + @($texts)) {
    $t = Norm (Read-Any $f.FullName)
    $where = $t -match 'krak|krk|cracow|krakiv|krakov'
    $when = (@(Numbers $t) -contains 12) -or $t -match 'grud|hrud|dwunast|dvanad|december|grudzien'
    if ($where -and $when) {
      if (-not (Like $f.Name $W.ad)) { Note ('ogłoszenie w pliku ' + $f.Name) }
      $w = Where-Is $f; if ($w) { Note "ogłoszenie $w" }
      return $true
    }
    if (-not $half -and ($named -contains $f) -and ($where -or $when)) { $half = $(if ($where) { 'ogłoszenie: brak daty' } else { 'ogłoszenie: brak miejsca' }) }
  }
  if ($half) { Note $half }
  $false
}

# 4: koszt 1538 w pliku koszt (albo w innym pliku ucznia: wtedy uwaga).
$pts['4 koszt'] = Try-Point {
  $named = @($texts | Where-Object { Like $_.Name $W.cost })
  foreach ($f in @($named) + @($texts)) {
    $n = @(Numbers (Read-Any $f.FullName))
    if ($n -contains $Cost) {
      if (-not (Like $f.Name $W.cost)) { Note ('koszt w pliku ' + $f.Name) }
      $w = Where-Is $f; if ($w) { Note "koszt $w" }
      return $true
    }
  }
  foreach ($f in $named) { $n = @(Numbers (Read-Any $f.FullName)); if ($n.Count) { Note ('koszt: wpisano ' + ($n -join ' ')); break } }
  $false
}

# Obrazki z Prepare, rozpoznane po odcisku (także po zmianie nazwy i rozszerzenia).
$picFiles = @{}
foreach ($f in $all) { $h = $hash[$f.FullName]; if ($h -and $picHash.ContainsKey($h)) { if (-not $picFiles[$h]) { $picFiles[$h] = @() }; $picFiles[$h] += $f } }
if (-not $st8) {   # Prepare starszą wersją: tylko po nazwach
  foreach ($p in $Pictures) { $k = 'n:' + $p; $picHash[$k] = $p; $picFiles[$k] = @($all | Where-Object { $_.Name -eq $p -or (Like $_.Name @((Base-Name $p))) }) }
}
function Photo-Dir($f) {   # folder zdjęć, w którym leży plik (on albo folder nad nim, aż do pulpitu)
  $d = $f.Directory
  while ($d -and $roots -notcontains $d.FullName) {
    if (Like $d.Name $W.photos) { return $d.FullName }
    $d = $d.Parent
  }
  $null
}

# 5: 3 obrazki w folderze Zdjęcia (najlepiej w Gazetce), w Skrzynce żaden.
$pts['5 zdjęcia'] = Try-Point {
  $inDir = 0; $left = 0; $dirs = @{}; $loose = @{}
  foreach ($h in @($picHash.Keys)) {
    $fs = @($picFiles[$h])
    $pd = @($fs | ForEach-Object { Photo-Dir $_ } | Where-Object { $_ })
    if ($pd.Count) { $inDir++; $dirs[$pd[0]] = 1 }
    elseif ($gaz) {   # w podfolderze Gazetki o innej nazwie („Nowy folder”)
      $sub = @($fs | Where-Object { (Under $_.FullName $gaz) -and $_.DirectoryName -ne $gaz })
      if ($sub.Count) { $loose[$sub[0].DirectoryName] = 1 }
    }
    if (@($fs | Where-Object { $_.DirectoryName -eq $box }).Count) { $left++ }
  }
  if ($inDir -lt 3 -and $loose.Count -eq 1) {
    $ld = @($loose.Keys)[0]
    $n = @($picHash.Keys | Where-Object { @($picFiles[$_] | Where-Object { $_.DirectoryName -eq $ld -or (Photo-Dir $_) }).Count }).Count
    if ($n -ge 3) { $inDir = 3; $dirs[$ld] = 1; Note ('folder na zdjęcia: ' + (Split-Path $ld -Leaf)) }
  }
  foreach ($d in $dirs.Keys) { if (-not (Under $d $gaz)) { Note ('folder Zdjęcia ' + (Where-Is ([pscustomobject]@{ FullName = (Join-Path $d 'x') }))) } }
  if ($inDir -ge 3 -and $left) { Note "zdjęcia skopiowane, nie przeniesione ($left w Skrzynce)" }
  if ($inDir -lt 3) { Note "zdjęcia w folderze: $inDir/3" }
  $inDir -ge 3
}

# 6: zdjęcie choinki ma nazwę „choinka” (albo drzewko, ялинка…), a nie IMG_0815.
$pts['6 choinka'] = Try-Point {
  $h = @($picHash.Keys | Where-Object { $picHash[$_] -eq $Photo })[0]
  $fs = @($picFiles[$h])
  if (@($fs | Where-Object { Like $_.Name $W.tree }).Count) {
    if (@($fs | Where-Object { (Like $_.Name $W.tree) -and $ImageExt -notcontains $_.Extension.ToLower() }).Count) { Note 'choinka bez rozszerzenia .jpg' }
    return $true
  }
  $other = @($fs | Where-Object { (Base-Name $_.Name) -ne 'IMG_0815' })
  if ($other.Count) { Note ('choinka: nazwa ' + $other[0].Name) }
  $false
}

# 7: żadnej reklamy (po odcisku albo po nazwie), poza Koszem.
$adsLeft = @($all | Where-Object { ($adHash -contains $hash[$_.FullName]) -or ((Like $_.Name @('reklama')) -and (Under $_.FullName $box)) } | Sort-Object FullName -Unique).Count
$pts["7 reklamy (zostało $adsLeft)"] = $adsLeft -eq 0

# 8: skrót do Kalkulatora na pulpicie albo w folderze na pulpicie.
$pts['8 skrót do Kalkulatora'] = Try-Point {
  foreach ($s in @(Shortcuts-In $desk)) {
    $leaf = if ($s.Target) { Split-Path $s.Target -Leaf } else { '' }
    if ($leaf -match '^(calc|calculator|win32calc)\.exe$' -or $s.Args -match 'Calculator' -or $s.Target -match 'Calculator' -or (Like $s.File.Name $W.calc)) {
      if ($s.File.DirectoryName -ne $desk) { Note 'skrót do Kalkulatora nie na pulpicie' }
      return $true
    }
  }
  $false
}

# Quiz: plik quiz na pulpicie albo kopia zapisana gdzie indziej (liczy się lepsza).
$good = 0
$qfs = @()
if (Test-Path -LiteralPath $quiz) { $qfs += Get-Item -LiteralPath $quiz }
$qfs += @($all | Where-Object { (Is-Text $_) -and $_.Length -lt 200KB -and $_.FullName -ne $quiz -and (Is-New $_) -and ((Norm (Read-Any $_.FullName)) -match 'narysujesz') })
$best = $null
foreach ($f in $qfs) {
  $sc = Score-Quiz $f.FullName $Answers $Options
  if ($sc -lt 0) { Note ('quiz: nie da się odczytać ' + $f.Name); continue }
  if ($sc -gt $good -or -not $best) { if ($sc -gt $good) { $good = $sc }; $best = $f }
}
if ($best -and $best.FullName -ne $quiz -and $good) { Note ('quiz zapisany jako ' + $best.Name + $(if (Where-Is $best) { ' ' + (Where-Is $best) } else { '' })) }
if (-not $qfs.Count) { Note 'brak pliku quiz' }

$miss = @($pts.Keys | Where-Object { -not $pts[$_] })
$line = "wynik: $($pts.Count - $miss.Count)/$($pts.Count) | quiz: $good/$($Answers.Count)"
if ($miss.Count) { $line += ' | brak: ' + ($miss -join ', ') }
if ($notes.Count) { $line += ' | uwagi: ' + ($notes -join ', ') }
# Usunięte pliki, które miały zostać (po odcisku: zmiana nazwy się nie liczy).
$gone = @()
if ($st8) {
  foreach ($h in $decHash.Keys) {
    $nm = $decHash[$h]
    if (-not @($all | Where-Object { $hash[$_.FullName] -eq $h -or (Base-Name $_.Name) -eq (Base-Name $nm) }).Count) { $gone += $nm }
  }
}
if ($gone.Count) { $line += ' | uwaga, zniknęło: ' + ($gone -join ', ') }
Write-Output $line
