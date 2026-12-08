# Krok 2: sprawdza 9 zadań z Obozu i quiz (5 pytań). Niczego nie zmienia.
# Format pliku liczy się po zawartości, nie po rozszerzeniu. Listy: z dokumentu ODT albo DOCX
# (z przycisków listy we Writerze); lista wpisana ręcznie („- śpiwór”, „1. Pobudka”) też daje
# punkt, z uwagą. Plik zapisany w Dokumentach albo na pulpicie zamiast w Obozie: punkt i uwaga.
#HEAD
#LIB
$st8 = $null
try { $st8 = Get-Content -LiteralPath $state -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json } catch { }
if (-not $st8 -and -not (Test-Path -LiteralPath $mat)) { Write-Output 'brak lekcji na tym komputerze (najpierw Prepare)'; return }
$since = if ($st8) { ([datetime]$st8.t).ToLocalTime().AddSeconds(-5) } elseif (Test-Path -LiteralPath $task) { (Get-Item -LiteralPath $task).CreationTime.AddMinutes(-1) } else { (Get-Date).AddHours(-2) }
$notes = New-Object Collections.ArrayList
function Note([string]$t) { if (-not $notes.Contains($t)) { [void]$notes.Add($t) } }
function Under([string]$path, [string]$dir) { $dir -and $path.ToLower().StartsWith($dir.TrimEnd('\').ToLower() + '\') }
function Is-New($f) { $f.LastWriteTime -ge $since -or $f.CreationTime -ge $since }

$roots = @(Student-Roots $hp)
$all = @($roots | ForEach-Object { Files $_ } | Where-Object { $_.Name -notlike '.~lock*' -and $_.Name -notlike '~$*' } | Sort-Object FullName -Unique)
$planHash = if ($st8) { [string]$st8.plan } else { '' }
$riddleHash = if ($st8) { [string]$st8.riddle } else { '' }
$hash = @{}
foreach ($f in $all) { if ($f.Length -lt 10MB) { $hash[$f.FullName] = Sha $f.FullName } }
function Where-Is($f) {
  $p = $f.FullName
  if (Under $p $obz) { return '' }
  if (Under $p $mat) { return 'w Materiałach' }
  foreach ($r in @(@('Desktop', 'na pulpicie'), @('Documents', 'w Dokumentach'), @('Pictures', 'w Obrazach'), @('Downloads', 'w Pobranych'))) {
    if (Under $p (Join-Path $hp $r[0])) { return $r[1] }
  }
  'gdzie indziej'
}
$pts = [ordered]@{}

# 1: folder Obóz (na pulpicie albo gdziekolwiek).
$obz = $null
# Bez folderu „Materiały - obóz” od Prepare: jego nazwa też zawiera „obóz”.
$cand = @($roots | ForEach-Object { Dirs $_ } | Where-Object { $_.FullName -ne $mat -and -not (Under $_.FullName $mat) -and (Like $_.Name $W.oboz) })
if ($cand.Count) {
  $top = @($cand | Where-Object { $_.Parent.FullName -eq $desk })
  $obz = (@($(if ($top.Count) { $top } else { $cand }) | Sort-Object { @(Files $_.FullName).Count } -Descending)[0]).FullName
  if ((Split-Path $obz) -ne $desk) { Note ('folder Obóz ' + (Where-Is ([pscustomobject]@{ FullName = $obz }))) }
}
# Nowy folder na pulpicie z inną nazwą („Nowy folder”, „Bruh”): uczeń go utworzył, tylko nie nazwał. Punkt i uwaga.
if (-not $obz) {
  $new = @(Get-ChildItem -LiteralPath $desk -Directory -Force -ErrorAction SilentlyContinue | Where-Object { $_.FullName -ne $mat -and $_.CreationTime -ge $since })
  if ($new.Count) { $obz = $new[0].FullName; Note ('folder nazywa się „' + $new[0].Name + '”, nie Obóz') }
}
$pts['1 Obóz'] = [bool]$obz

# Dokumenty ucznia z planem: nowe albo w Obozie, w których jest co najmniej 3 rzeczy z planu.
$docs = @()
foreach ($f in $all) {
  if ($hash[$f.FullName] -and ($hash[$f.FullName] -eq $planHash -or $hash[$f.FullName] -eq $riddleHash)) { continue }
  if (-not ((Is-New $f) -or (Under $f.FullName $obz))) { continue }
  if ($f.FullName -eq $task -or $f.FullName -eq $quiz -or $f.Length -gt 5MB) { continue }
  $fmt = Doc-Format $f.FullName
  if ($fmt -notin @('odt', 'docx', 'doc', 'rtf', 'pdf', 'txt')) { continue }
  $paras = @()
  if ($fmt -ne 'pdf' -and $fmt -ne 'doc') {
    $paras = @(Doc-Paragraphs $f.FullName)
    $hits = @($Pack | Where-Object { $it = $_; @($paras | Where-Object { Like $_.Text @($it) }).Count }).Count
    if ($hits -lt 3) { continue }
  }
  $docs += [pscustomobject]@{ File = $f; Format = $fmt; Paras = $paras }
}
function Best-Doc([string[]]$formats) {
  $d = @($docs | Where-Object { $formats -contains $_.Format })
  $in = @($d | Where-Object { Under $_.File.FullName $obz })
  if ($in.Count) { return $in[0] }
  if ($d.Count) { return $d[0] }
  $null
}
function Doc-Note($d, [string]$what, [string]$ext) {
  $w = Where-Is $d.File; if ($w) { Note "$what $w" }
  if ($ext -and $d.File.Extension.ToLower() -ne $ext) { Note ("$what ma rozszerzenie " + $(if ($d.File.Extension) { $d.File.Extension } else { 'brak' })) }
}

# 2: ODT.
$odt = Best-Doc @('odt')
$pts['2 ODT'] = [bool]$odt
if ($odt) { Doc-Note $odt 'ODT' '.odt' }

# 7: DOCX (stary .doc też, z uwagą).
$docx = Best-Doc @('docx')
if (-not $docx) { $docx = Best-Doc @('doc'); if ($docx) { Note 'Word zapisany jako stary .doc' } }
$pts['7 DOCX'] = [bool]$docx
if ($docx) { Doc-Note $docx 'DOCX' $(if ($docx.Format -eq 'docx') { '.docx' } else { '.doc' }) }

# 8: PDF (nowy, nie zagadka).
$pdf = Best-Doc @('pdf')
$pts['8 PDF'] = [bool]$pdf
if ($pdf) { Doc-Note $pdf 'PDF' '.pdf' }

# Listy: z każdego dokumentu z akapitami; liczy się najlepszy wynik.
$listDocs = @($docs | Where-Object { $_.Paras.Count })
function Find-Para($paras, [string]$item) { @($paras | Where-Object { Like $_.Text.Trim() @($item) }) }
function List-Point([string[]]$items, [int]$need, [string[]]$kinds, [string]$what) {
  $manual = $false; $wrong = ''
  foreach ($d in $listDocs) {
    $ps = @($items | ForEach-Object { $f = @(Find-Para $d.Paras $_); if ($f.Count) { $f[0] } })
    if (@($ps | Where-Object { $_.Level -and $kinds -contains $_.Kind }).Count -ge $need) { return $true }
    if (@($ps | Where-Object { -not $_.Level -and $kinds -contains $_.Manual }).Count -ge $need) { $manual = $true }
    $other = @($ps | Where-Object { $_.Level } | ForEach-Object { $_.Kind } | Select-Object -Unique)
    if (@($ps | Where-Object { $_.Level }).Count -ge $need -and $other.Count) { $wrong = $other[0] }
  }
  if ($manual) { Note "$what`: lista wpisana ręcznie"; return $true }
  $pl = @{ bullet = 'punktowana'; number = 'numerowana cyframi'; letter = 'numerowana literami'; none = 'bez znaków' }
  if ($wrong) { Note "$what`: lista $($pl[$wrong])" }
  $false
}
$pts['3 lista punktowana'] = Try-Point { List-Point $Pack 4 @('bullet') 'co zabrać' }
$pts['4 lista numerowana'] = Try-Point {
  if (List-Point $Day 4 @('number') 'plan dnia') { return $true }
  if (List-Point $Day 4 @('letter') 'plan dnia') { Note 'plan dnia: literami zamiast cyfr'; return $true }
  $false
}
$pts['5 lista a, b, c'] = Try-Point {
  if (List-Point $Rules 2 @('letter') 'zasady') { return $true }
  # Litery a, b, c w innym miejscu (np. w „Grupy”): uczeń umie zrobić taką listę. Punkt i uwaga.
  foreach ($d in $listDocs) { if (@($d.Paras | Where-Object { $_.Level -and $_.Kind -eq 'letter' }).Count -ge 2) { Note 'litery a, b, c nie w „Zasady”'; return $true } }
  $false
}

# 6: lista wielopoziomowa: imiona głębiej niż nazwa grupy (poziom listy albo wcięcie).
$pts['6 lista wielopoziomowa'] = Try-Point {
  $indent = $false
  foreach ($d in $listDocs) {
    $ok = 0; $okIndent = 0
    $group = $null
    foreach ($p in $d.Paras) {
      $t = $p.Text.Trim()
      if (-not $t) { continue }
      if (@($Groups.Keys | Where-Object { Like $t @($_) }).Count -and $t.Length -lt 20) { $group = $p; continue }
      if (-not $group) { continue }
      $kid = @($Groups.Values | ForEach-Object { $_ } | Where-Object { (Loose $t) -eq (Loose $_) -or (Like $t @($_)) -and $t.Length -lt 20 }).Count
      if (-not $kid) { if ($t.Length -ge 20) { $group = $null }; continue }
      if ($p.Level -gt $group.Level) { $ok++ }
      elseif ($p.Level -eq $group.Level -and $p.Indent -and -not $group.Indent) { $okIndent++ }
    }
    if ($ok -ge 3) { return $true }
    if ($ok + $okIndent -ge 3) { $indent = $true }
  }
  if ($indent) { Note 'grupy: wcięcie zamiast listy wielopoziomowej'; return $true }
  $false
}

# 9: zagadka z rozszerzeniem .pdf (rozpoznana po odcisku, nazwa dowolna).
$pts['9 zagadka.pdf'] = Try-Point {
  $rs = @($all | Where-Object { $riddleHash -and $hash[$_.FullName] -eq $riddleHash })
  if (-not $st8) { $rs = @($all | Where-Object { (Base-Name $_.Name) -eq $Riddle -or $_.Name -eq $Riddle }) }
  if (@($rs | Where-Object { $_.Extension -ieq '.pdf' }).Count) { return $true }
  $e = @($rs | Where-Object { $_.Extension } | ForEach-Object { $_.Extension })
  if ($e.Count) { Note ('zagadka: rozszerzenie ' + $e[0]) }
  $false
}

# Quiz: plik na pulpicie albo kopia zapisana gdzie indziej (liczy się lepsza).
$good = 0
$qfs = @()
if (Test-Path -LiteralPath $quiz) { $qfs += Get-Item -LiteralPath $quiz }
$qfs += @($all | Where-Object { $_.FullName -ne $quiz -and $_.Length -lt 200KB -and (Is-New $_) -and (Doc-Format $_.FullName) -eq 'txt' -and ((Norm (Read-Any $_.FullName)) -match 'pogrubienia') })
$best = $null
foreach ($f in $qfs) {
  $sc = Score-Quiz $f.FullName $Answers $Options
  if ($sc -lt 0) { continue }
  if ($sc -gt $good -or -not $best) { if ($sc -gt $good) { $good = $sc }; $best = $f }
}
if ($best -and $best.FullName -ne $quiz -and $good) { Note ('quiz zapisany jako ' + $best.Name) }

$miss = @($pts.Keys | Sort-Object { [int]($_ -split ' ')[0] } | Where-Object { -not $pts[$_] })
$line = "wynik: $($pts.Count - $miss.Count)/$($pts.Count) | quiz: $good/$($Answers.Count)"
if ($miss.Count) { $line += ' | brak: ' + ($miss -join ', ') }
if ($notes.Count) { $line += ' | uwagi: ' + ($notes -join ', ') }
Write-Output $line
