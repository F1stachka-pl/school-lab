# Lekcja „Ożyw prezentację”, krok 2: czyta najnowszy plik .odp z pulpitu ucznia (uczeń zapisuje
# Ctrl+S) i sprawdza 6 zadań i bonus (quiz). Niczego nie zmienia; działa też przy otwartym pliku.
# Plik do wysłania: lessons/prezentacja/Układ Słoneczny.odp (tworzy go make-prezentacja.py).
#HEAD
# Najpierw plik ucznia (Układ Słoneczny*.odp), potem inny .odp; nigdy gotowy przykład z kroku 1.
$all = @(Get-ChildItem -LiteralPath $desk -Filter '*.odp' -File -ErrorAction SilentlyContinue |
  Where-Object { $_.Name -notlike '.~lock*' -and $_.Name -notlike 'PRZYK*' } | Sort-Object LastWriteTime -Descending)
$f = @($all | Where-Object { $_.Name -like 'Układ Słoneczny*' }) + $all | Select-Object -First 1
if (-not $f) { Write-Output 'brak pliku .odp na pulpicie'; return }
Add-Type -AssemblyName System.IO.Compression
$fs = [IO.File]::Open($f.FullName, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::ReadWrite)
try {
  $z = [IO.Compression.ZipArchive]::new($fs, [IO.Compression.ZipArchiveMode]::Read)
  $e = $z.GetEntry('content.xml')
  if (-not $e) { throw "$($f.Name) to nie jest prezentacja LibreOffice" }
  $rd = [IO.StreamReader]::new($e.Open(), [Text.Encoding]::UTF8)
  $xml = New-Object Xml.XmlDocument
  $xml.LoadXml($rd.ReadToEnd())
  $rd.Dispose(); $z.Dispose()
} finally { $fs.Dispose() }

# $U, nie $N: zmienne w PowerShell nie rozróżniają wielkości liter ($n nadpisałoby tabelę).
$U = @{
  draw = 'urn:oasis:names:tc:opendocument:xmlns:drawing:1.0'; presentation = 'urn:oasis:names:tc:opendocument:xmlns:presentation:1.0'
  style = 'urn:oasis:names:tc:opendocument:xmlns:style:1.0'; smil = 'urn:oasis:names:tc:opendocument:xmlns:smil-compatible:1.0'
  anim = 'urn:oasis:names:tc:opendocument:xmlns:animation:1.0'; xlink = 'http://www.w3.org/1999/xlink'
}
$ns = [Xml.XmlNamespaceManager]::new($xml.NameTable)
foreach ($k in $U.Keys) { $ns.AddNamespace($k, $U[$k]) }
# Właściwości slajdu (przejście, czas, ukrycie) są w stylu strony.
$ps = @{}
foreach ($s in $xml.SelectNodes('//style:style[@style:family="drawing-page"]', $ns)) {
  $ps[$s.GetAttribute('name', $U.style)] = $s.SelectSingleNode('style:drawing-page-properties', $ns)
}
function Prop($pg, [string]$pre, [string]$attr) {
  $p = $ps[$pg.GetAttribute('style-name', $U.draw)]
  if ($p) { $p.GetAttribute($attr, $U[$pre]) } else { '' }
}
$pages = @{}
foreach ($pg in $xml.SelectNodes('//draw:page', $ns)) { $pages[$pg.GetAttribute('name', $U.draw)] = $pg }
$main = 'Tytuł', 'Słońce', 'Planety', 'Ziemia'
$planets = 'Merkury', 'Wenus', 'Ziemia', 'Mars', 'Jowisz', 'Saturn', 'Uran', 'Neptun'
function Transition($pg) {
  $t = Prop $pg 'smil' 'type'
  if (-not $t) { # Przejście slajdu nie ma smil:targetElement; z nim to efekt animacji obiektu (np. zanikanie tytułu).
  $tf = $pg.SelectSingleNode('.//anim:transitionFilter[not(@smil:targetElement)]', $ns); if ($tf) { $t = $tf.GetAttribute('type', $U.smil) + '/' + $tf.GetAttribute('subtype', $U.smil) } }
  else { $t += '/' + (Prop $pg 'smil' 'subtype') }
  $t
}
# Nazwy obiektów z animacją wejścia, w kolejności pokazu. Kółko w grupie liczy się jako cała grupa (planeta).
function Animated($pg) {
  foreach ($a in @($pg.SelectNodes('.//anim:par[@presentation:preset-class="entrance"]', $ns))) {
    $t = $a.SelectSingleNode('.//*[@smil:targetElement]', $ns)
    if (-not $t) { continue }
    $id = $t.GetAttribute('targetElement', $U.smil)
    $el = $pg.SelectSingleNode(".//*[@xml:id='$id' or @draw:id='$id']", $ns)
    while ($el -and $el -ne $pg -and -not $el.GetAttribute('name', $U.draw)) { $el = $el.ParentNode }
    if ($el -and $el -ne $pg) { $el.GetAttribute('name', $U.draw) }
  }
}
$miss = @(); $ok = 0
# Slajd do ukrycia szukamy po tekście: polski LibreOffice przy zapisie zmienia nazwę slajdu
# zaczynającą się od „Slajd” na „page5” (uznaje ją za nazwę domyślną).
$hideP = $null
foreach ($pg in $xml.SelectNodes('//draw:page', $ns)) { if ($pg.InnerText -match 'do ukrycia') { $hideP = $pg; break } }
foreach ($pn in $main) { if (-not $pages[$pn]) { $miss += "brak slajdu $pn" } }
if (-not $hideP) { $miss += 'brak slajdu do ukrycia' }
if ($miss.Count) { Write-Output ("$($f.Name) | " + ($miss -join ', ')); return }

$tr = @($main | ForEach-Object { Transition $pages[$_] })
if (-not @($tr | Where-Object { -not $_ }).Count -and @($tr | Select-Object -Unique).Count -eq 1) { $ok++ }
elseif (@($tr | Where-Object { -not $_ }).Count) { $miss += "przejścia ($(@($tr | Where-Object { $_ }).Count)/4 slajdów)" }
else { $miss += 'przejścia (różne na slajdach)' }

$noTitle = @($main | Where-Object { @(Animated $pages[$_]) -notcontains 'Tytuł slajdu' })
if (-not $noTitle.Count) { $ok++ } else { $miss += "animacja tytułu (brak: $($noTitle -join ', '))" }

$seq = @(); foreach ($x in @(Animated $pages['Planety'])) { if ($planets -contains $x -and $seq -notcontains $x) { $seq += $x } }
if (($seq -join ',') -eq ($planets -join ',')) { $ok++ }
elseif ($seq.Count -lt 8) { $miss += "kolejność planet (animacji: $($seq.Count)/8)" }
else { $miss += 'kolejność planet (zła kolejność)' }

if ((Prop $hideP 'presentation' 'visibility') -eq 'hidden') { $ok++ } else { $miss += 'ukryty slajd' }

$auto = @($main | Where-Object {
  $d = Prop $pages[$_] 'presentation' 'duration'
  (Prop $pages[$_] 'presentation' 'transition-type') -eq 'automatic' -and $d -and [Math]::Abs([Xml.XmlConvert]::ToTimeSpan($d).TotalSeconds - 5) -lt 0.5
})
if ($auto.Count -eq 4) { $ok++ } else { $miss += "automatycznie po 5 s ($($auto.Count)/4 slajdów)" }

$set = $xml.SelectSingleNode('//presentation:settings', $ns)
if ($set -and $set.GetAttribute('endless', $U.presentation) -eq 'true') { $ok++ } else { $miss += 'pętla' }

# Bonus: odpowiedzi w quizie prowadzą do „Dobrze!” albo „Spróbuj jeszcze raz”, oba slajdy ukryte.
$bonus = 'nie'
$q = $pages['Quiz']
if ($q -and $pages['Dobrze!'] -and $pages['Spróbuj jeszcze raz']) {
  $good = 0
  foreach ($a in 'Mars', 'Jowisz', 'Ziemia', 'Neptun') {
    $sh = $q.SelectSingleNode(".//*[@draw:name='$a']", $ns)
    $l = if ($sh) { $sh.SelectSingleNode('.//presentation:event-listener', $ns) } else { $null }
    $want = if ($a -eq 'Jowisz') { '#Dobrze!' } else { '#Spróbuj jeszcze raz' }
    if ($l -and $l.GetAttribute('href', $U.xlink) -eq $want) { $good++ }
  }
  $hid = @('Dobrze!', 'Spróbuj jeszcze raz' | Where-Object { (Prop $pages[$_] 'presentation' 'visibility') -eq 'hidden' }).Count
  if ($good -eq 4 -and $hid -eq 2) { $bonus = 'TAK' } elseif ($good -or $hid) { $bonus = "w trakcie (odpowiedzi $good/4, ukryte $hid/2)" }
}
$line = "$($f.Name) ($($f.LastWriteTime.ToString('HH:mm'))) | wynik: $ok/6"
if ($miss.Count) { $line += ' | brak: ' + ($miss -join ', ') }
Write-Output ($line + " | bonus quiz: $bonus")
