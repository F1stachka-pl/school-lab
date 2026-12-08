# Krok 2: sprawdza raport (8 danych komputera, 4 licencje, kompatybilność), odinstalowanie Super
# Paska, rozmiar tekstu i quiz (8 pytań). Niczego nie zmienia. Dane w raporcie porównuje z tym
# komputerem: raport przepisany od sąsiada ma inną nazwę komputera (uwaga „inny komputer”).
# Raport zapisany pod inną nazwą albo w Dokumentach też się liczy (lepsza kopia).
#HEAD
#LIB
$st8 = $null
try { $st8 = Get-Content -LiteralPath $state -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json } catch { }
if (-not $st8 -and -not (Test-Path -LiteralPath $report)) { Write-Output 'brak lekcji na tym komputerze (najpierw Prepare)'; return }
$since = if ($st8) { ([datetime]$st8.t).ToLocalTime().AddSeconds(-5) } else { (Get-Date).AddHours(-2) }
$T = Truth
$notes = New-Object Collections.ArrayList
function Note([string]$t) { if (-not $notes.Contains($t)) { [void]$notes.Add($t) } }
function Flat([string]$s) { (Norm $s) -replace '[^a-z0-9]', '' }

$Labels = @('nazwa komputera', 'system operacyjny', 'wersja systemu', 'typ systemu', 'zainstalowana pamiec', 'pamiec ram', 'karta graficzna',
  'wersja sterownika', 'karta sieciowa', 'licencje', 'kompatybilnosc', 'czy zadziala', 'odpowiedz') + @($Licenses | ForEach-Object { Norm $_[0] })
function Is-Label([string]$line) { $n = (Norm $line).Trim(); @($Labels | Where-Object { $n.StartsWith($_) }).Count -gt 0 }
# Wartość pola: po dwukropku w linii z etykietą, a gdy pusto, następna linia (jeśli nie jest etykietą).
function Field($lines, [string[]]$labels) {
  for ($i = 0; $i -lt $lines.Count; $i++) {
    $n = (Norm $lines[$i]).Trim()
    $hit = @($labels | Where-Object { $n.StartsWith((Norm $_)) })
    if (-not $hit.Count) { continue }
    $l = $lines[$i]
    $rest = if ($l.Contains(':')) { $l.Substring($l.IndexOf(':') + 1) } else { (($l.Trim() -split '\s+') | Select-Object -Skip (@($hit[0] -split ' ').Count)) -join ' ' }
    $rest = $rest.Trim()
    if (-not $rest) {
      for ($j = $i + 1; $j -lt $lines.Count; $j++) {
        if (-not $lines[$j].Trim()) { continue }
        if (-not (Is-Label $lines[$j])) { $rest = $lines[$j].Trim() }
        break
      }
    }
    return $rest
  }
  ''
}
# Nazwa urządzenia (karta graficzna, sieciowa): słowa z modelem (cyfry) albo co najmniej 2 słowa nazwy.
$Skip = @('microsoft', 'corporation', 'corp', 'inc', 'r', 'tm', 'graphics', 'adapter', 'family', 'controller', 'the', 'network', 'connection', 'series', 'device', 'pci', 'express')
function Device-Ok([string]$value, [string[]]$names) {
  $v = Flat $value
  if ($v.Length -lt 3) { return $false }
  foreach ($nm in $names) {
    $tok = @((Norm $nm) -split '[^a-z0-9]+' | Where-Object { $_.Length -ge 2 -and $Skip -notcontains $_ } | Select-Object -Unique)
    if (-not $tok.Count) { continue }
    $model = @($tok | Where-Object { $_ -match '\d' -and $_.Length -ge 3 })
    $hit = @($tok | Where-Object { $v.Contains($_) -or ($_.Length -ge 5 -and (Like $value @($_))) })
    if (@($model | Where-Object { $hit -contains $_ }).Count) { return $true }
    if (-not $model.Count -and $hit.Count -ge [math]::Min(2, $tok.Count)) { return $true }
  }
  $false
}
# Rodzaje po kolei; znalezione słowo wycina się, żeby „bezpłatna” nie liczyła się też jako „płatna”.
function Kind-Of([string]$value) {
  $v = Flat $value
  $out = @()
  foreach ($k in $Kinds.Keys) {
    $w = @($Kinds[$k] | Where-Object { $v.Contains($_) })
    if ($w.Count) { $out += $k; foreach ($x in $w) { $v = $v.Replace($x, '|') } }
  }
  $out
}
$KindPl = @{ open = 'open source'; shareware = 'shareware'; commercial = 'komercyjna'; freeware = 'freeware' }

function Score-Report([string]$path) {
  $p = [ordered]@{}; $nt = New-Object Collections.ArrayList
  $lines = @((Read-Any $path) -split "\r?\n")
  $v = Field $lines @('nazwa komputera')
  $p['1 nazwa komputera'] = (Flat $v) -and ((Flat $v).Contains((Flat $T.Name)) -or (Like $v @($T.Name)))
  if ((Flat $v).Length -ge 3 -and -not $p['1 nazwa komputera']) { [void]$nt.Add("nazwa komputera „$v” (inny komputer?)") }

  $v = Field $lines @('system operacyjny')
  $num = if ($T.Caption -match 'Windows (\d+)') { $Matches[1] } else { '' }
  $eds = @(($T.Caption -replace '^.*Windows\s+\d+\s*', '') -split '\s+' | Where-Object { $_ })
  $edPl = @{ home = 'domowa|home'; education = 'edukac|educat|education|szkol'; enterprise = 'enterprise|firm|korpor'; pro = 'pro'; professional = 'pro' }
  $okNum = $num -and ((Norm $v) -match "(?<!\d)$num(?!\d)")
  $okEd = @($eds | Where-Object { $e = (Norm $_); $pat = if ($edPl[$e]) { $edPl[$e] } else { [regex]::Escape($e) }; (Norm $v) -match $pat }).Count -gt 0
  $p['2 system i wydanie'] = $okNum -and ($okEd -or -not $eds.Count)
  if ($okNum -and -not $p['2 system i wydanie']) { [void]$nt.Add('system bez wydania (' + ($eds -join ' ') + ')') }

  $v = Flat (Field $lines @('wersja systemu'))
  $p['3 wersja systemu'] = [bool]($v -and @($T.Version | Where-Object { $v.Contains((Flat $_)) }).Count)

  $v = Norm (Field $lines @('typ systemu'))
  $p['4 32/64 bity'] = if ($T.Is64) { $v -match '64' -and $v -notmatch '32' } else { $v -match '32' -and $v -notmatch '64' }
  if ($T.Is64 -and $v -match '64' -and $v -match '32') { [void]$nt.Add('typ systemu: wpisane 32 i 64') }

  $v = Field $lines @('zainstalowana pamiec', 'pamiec ram', 'pamiec')
  $ram = $false
  foreach ($m in [regex]::Matches($v, '\d+(?:[\.,]\d+)?')) {
    $g = [double]($m.Value -replace ',', '.'); if ($g -ge 512) { $g = $g / 1024 }
    if ([math]::Abs($g - $T.RamGB) -le 0.6 -or [math]::Abs($g - $T.Usable) -le 0.6) { $ram = $true }
  }
  $p['5 pamięć RAM'] = $ram

  $p['6 karta graficzna'] = Device-Ok (Field $lines @('karta graficzna')) $T.Gpus
  $v = (Field $lines @('wersja sterownika', 'sterownik')) -replace '[^\d\.]', ''
  $p['7 wersja sterownika'] = [bool]($v -and @($T.Drivers | Where-Object { $v.Contains($_) -or ($v.Length -ge 6 -and $_.EndsWith($v)) }).Count)
  $p['8 karta sieciowa'] = Device-Ok (Field $lines @('karta sieciowa')) $T.Nets

  $i = 9
  foreach ($l in $Licenses) {
    $k = @(Kind-Of (Field $lines @($l[0])))
    $p["$i licencja $($l[0])"] = $k.Count -eq 1 -and $k[0] -eq $l[1]
    if ($k.Count -gt 1) { [void]$nt.Add("$($l[0]): kilka rodzajów naraz") }
    $i++
  }

  # Kompatybilność: tak / nie po nagłówku (linia z pytaniem „(tak / nie)” się nie liczy).
  $ans = ''
  $after = $false
  foreach ($l in $lines) {
    $n = Norm $l
    if ($n -match 'kompatybil|zgodnos') { $after = $true; continue }
    if (-not $after -or $n -match 'wymaga') { continue }
    $w = @($n -split '[^a-z]+')
    $yes = @($w | Where-Object { $_ -in @('tak', 'yes', 'zadziala', 'dziala', 'tak.', 'pracuje') }).Count -gt 0 -and $n -notmatch 'nie\s*zadziala|nie\s*dziala'
    $no = @($w | Where-Object { $_ -in @('nie', 'no', 'ni', 'net', 'nezadziala') }).Count -gt 0
    if ($n -match '\(\s*tak\s*/\s*nie\s*\)' ) { $rest = ($n -replace '^.*\(\s*tak\s*/\s*nie\s*\)\s*\??', ''); $w = @($rest -split '[^a-z]+'); $yes = $w -contains 'tak'; $no = $w -contains 'nie' }
    if ($yes -xor $no) { $ans = if ($yes) { 'tak' } else { 'nie' }; if ($n -match '^\s*odp') { break } }
  }
  $p['13 kompatybilność'] = $ans -and (($ans -eq 'tak') -eq [bool]$T.Galaxy)
  @{ p = $p; notes = $nt }
}

# Raport: plik na pulpicie albo kopia (np. „Zapisz jako” do Dokumentów); liczy się lepsza.
$cands = @()
if (Test-Path -LiteralPath $report) { $cands += Get-Item -LiteralPath $report }
$cands += @(Student-Roots $hp | ForEach-Object { Files $_ } | Where-Object { $_.FullName -ne $report -and $_.Length -lt 2MB -and
  ($_.LastWriteTime -ge $since -or $_.CreationTime -ge $since) -and $_.Extension -match '^\.(txt|rtf|docx|odt|)$' -and ((Norm (Read-Any $_.FullName)) -match 'nazwa komputera|raport serwis') })
$best = $null
foreach ($f in $cands) {
  $r = Score-Report $f.FullName
  $n = @($r.p.Values | Where-Object { $_ }).Count
  if (-not $best -or $n -gt $best.n) { $best = @{ r = $r; n = $n; f = $f } }
}
$pts = [ordered]@{}
if ($best) {
  foreach ($k in $best.r.p.Keys) { $pts[$k] = [bool]$best.r.p[$k] }
  foreach ($x in $best.r.notes) { Note $x }
  if ($best.f.FullName -ne $report -and $best.n) { Note ('raport zapisany jako ' + $best.f.Name) }
} else {
  $empty = Score-Report ''
  foreach ($k in $empty.p.Keys) { $pts[$k] = $false }
}

# 14: Super Pasek odinstalowany (wpis w Aplikacjach i folder znikły).
# 15: tekst co najmniej 125%.
Mount-Hive
try {
  $key = Test-Path -LiteralPath $AppKey
  $dir = Test-Path -LiteralPath $App
  $pts['14 Super Pasek odinstalowany'] = -not $key -and -not $dir
  if ($key -and -not $dir) { Note 'Super Pasek: usunięty folder, program dalej w Aplikacjach' }
  elseif ($key -and -not (Test-Path -LiteralPath $AppLnk)) { Note 'Super Pasek: usunięty tylko skrót' }
  elseif (-not $key -and $dir) { $pts['14 Super Pasek odinstalowany'] = $true; Note 'Super Pasek: został folder' }
  $scale = Text-Scale
  $pts['15 tekst 125%'] = $scale -ge 125
  if ($scale -gt 100 -and $scale -lt 125) { Note "tekst $scale%" }
} finally { Dismount-Hive }

# Quiz: plik na pulpicie albo kopia (liczy się lepsza).
$good = 0
$qfs = @()
if (Test-Path -LiteralPath $quiz) { $qfs += Get-Item -LiteralPath $quiz }
$qfs += @(Student-Roots $hp | ForEach-Object { Files $_ } | Where-Object { $_.FullName -ne $quiz -and $_.Length -lt 200KB -and ($_.LastWriteTime -ge $since -or $_.CreationTime -ge $since) -and
  $_.Extension -match '^\.(txt|rtf|docx|odt|)$' -and ((Norm (Read-Any $_.FullName)) -match 'klawisze trwale') })
$qbest = $null
foreach ($f in $qfs) {
  $sc = Score-Quiz $f.FullName $Answers $Options
  if ($sc -gt $good) { $good = $sc; $qbest = $f }
}
if ($qbest -and $qbest.FullName -ne $quiz) { Note ('quiz zapisany jako ' + $qbest.Name) }

$miss = @($pts.Keys | Where-Object { -not $pts[$_] })
$line = "wynik: $($pts.Count - $miss.Count)/$($pts.Count) | quiz: $good/$($Answers.Count)"
if ($miss.Count) { $line += ' | brak: ' + ($miss -join ', ') }
if ($notes.Count) { $line += ' | uwagi: ' + ($notes -join ', ') }
Write-Output $line
