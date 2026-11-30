# Krok 2: czyta prezentację ucznia z pulpitu (najpierw Moja prezentacja*.odp, potem najnowszy inny .odp,
# nigdy Układ Słoneczny z poprzedniej lekcji) i sprawdza 8 punktów zadania i bonus (pętla).
# Niczego nie zmienia; działa też przy otwartym pliku (uczeń zapisuje Ctrl+S).
#HEAD
$all = @(Get-ChildItem -LiteralPath $desk -Filter '*.odp' -File -ErrorAction SilentlyContinue |
  Where-Object { $_.Name -notlike '.~lock*' -and $_.Name -notlike 'Układ Słoneczny*' -and $_.Name -notlike 'PRZYK*' } |
  Sort-Object LastWriteTime -Descending)
$f = @($all | Where-Object { $_.Name -like 'Moja prezentacja*' }) + $all | Select-Object -First 1
if (-not $f) { Write-Output 'brak pliku .odp na pulpicie (zapisz jako Moja prezentacja.odp)'; return }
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

# $U, nie $N: zmienne w PowerShell nie rozróżniają wielkości liter.
$U = @{
  draw = 'urn:oasis:names:tc:opendocument:xmlns:drawing:1.0'; presentation = 'urn:oasis:names:tc:opendocument:xmlns:presentation:1.0'
  style = 'urn:oasis:names:tc:opendocument:xmlns:style:1.0'; smil = 'urn:oasis:names:tc:opendocument:xmlns:smil-compatible:1.0'
  anim = 'urn:oasis:names:tc:opendocument:xmlns:animation:1.0'; xlink = 'http://www.w3.org/1999/xlink'
  text = 'urn:oasis:names:tc:opendocument:xmlns:text:1.0'
}
$ns = [Xml.XmlNamespaceManager]::new($xml.NameTable)
foreach ($k in $U.Keys) { $ns.AddNamespace($k, $U[$k]) }
# Właściwości slajdu (przejście, czas) są w stylu strony.
$ps = @{}
foreach ($s in $xml.SelectNodes('//style:style[@style:family="drawing-page"]', $ns)) {
  $ps[$s.GetAttribute('name', $U.style)] = $s.SelectSingleNode('style:drawing-page-properties', $ns)
}
function Prop($pg, [string]$pre, [string]$attr) {
  $p = $ps[$pg.GetAttribute('style-name', $U.draw)]
  if ($p) { $p.GetAttribute($attr, $U[$pre]) } else { '' }
}
function Transition($pg) {
  $t = Prop $pg 'smil' 'type'
  if (-not $t) { # Przejście slajdu nie ma smil:targetElement; z nim to efekt animacji obiektu.
    $tf = $pg.SelectSingleNode('.//anim:transitionFilter[not(@smil:targetElement)]', $ns); if ($tf) { $t = $tf.GetAttribute('type', $U.smil) } }
  $t
}
$pages = @($xml.SelectNodes('//draw:page', $ns))
$pts = [ordered]@{}
$pts["1 min. 5 slajdów ($($pages.Count))"] = $pages.Count -ge 5
if (-not $pages.Count) { Write-Output "$($f.Name) | pusta prezentacja"; return }

# 2: na pierwszym slajdzie co najmniej 2 akapity z tekstem (tytuł i imię).
$paras = @($pages[0].SelectNodes('.//text:p', $ns) | Where-Object { $_.InnerText.Trim() }).Count
$pts['2 tytuł i imię na 1. slajdzie'] = $paras -ge 2

$img = @($xml.SelectNodes('//draw:page//draw:image', $ns)).Count
$pts["3 obrazki ($img/3)"] = $img -ge 3

$noTr = @($pages | Where-Object { -not (Transition $_) }).Count
$pts["4 przejścia (bez przejścia: $noTr)"] = $noTr -eq 0

$anim = @($pages | Where-Object { $_.SelectSingleNode('.//anim:par[@presentation:preset-class="entrance" or @presentation:preset-class="emphasis"]', $ns) }).Count
$pts["5 animacje obiektów ($anim/3 slajdów)"] = $anim -ge 3

$auto = $xml.SelectSingleNode('//draw:page//anim:par[@presentation:preset-class and (@presentation:node-type="after-previous" or @presentation:node-type="with-previous")]', $ns)
$pts['6 animacja Po poprzedniej / Z poprzednią'] = [bool]$auto

# 7: obiekt na ostatnim slajdzie wraca do pierwszego: akcja „pierwszy slajd” albo link do nazwy 1. slajdu.
# Polski LibreOffice zapisuje nazwę „Slajd 1” jako „page1”, więc liczą się wszystkie trzy nazwy.
$first = @(('#' + $pages[0].GetAttribute('name', $U.draw)), '#page1', '#Slajd 1')
$back = @($pages[-1].SelectNodes('.//presentation:event-listener', $ns) | Where-Object {
  $_.GetAttribute('action', $U.presentation) -eq 'first-page' -or $first -contains $_.GetAttribute('href', $U.xlink) })
$pts['7 przycisk na ostatnim slajdzie do pierwszego'] = [bool]$back.Count

$manual = @($pages | Where-Object { (Prop $_ 'presentation' 'transition-type') -ne 'automatic' }).Count
$pts["8 slajdy zmieniają się same (ręcznie: $manual)"] = $manual -eq 0

$set = $xml.SelectSingleNode('//presentation:settings', $ns)
$bonus = if ($set -and $set.GetAttribute('endless', $U.presentation) -eq 'true') { 'TAK' } else { 'nie' }
$miss = @($pts.Keys | Where-Object { -not $pts[$_] })
$line = "$($f.Name) ($($f.LastWriteTime.ToString('HH:mm'))) | wynik: $($pts.Count - $miss.Count)/$($pts.Count)"
if ($miss.Count) { $line += ' | brak: ' + ($miss -join ', ') }
Write-Output ($line + " | bonus pętla: $bonus")
