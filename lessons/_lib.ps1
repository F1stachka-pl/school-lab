# Pomocnicze funkcje dla kroków Check (wstawiane w miejsce #LIB). Uczniowie nie piszą idealnie:
# wielkie litery, brak polskich znaków, cyrylica, literówki, podwójne rozszerzenia, plik w innym
# folderze. Te funkcje to wybaczają.

# Małe litery, bez polskich znaków, cyrylica na łacinę: „Краків” = „krakiv”, „Ogłoszenie” = „ogloszenie”.
$LibCyr = @{ [char]0x430 = 'a'; [char]0x431 = 'b'; [char]0x432 = 'v'; [char]0x433 = 'h'; [char]0x491 = 'g'; [char]0x434 = 'd'
  [char]0x435 = 'e'; [char]0x454 = 'ie'; [char]0x436 = 'zh'; [char]0x437 = 'z'; [char]0x438 = 'y'; [char]0x456 = 'i'
  [char]0x457 = 'i'; [char]0x439 = 'i'; [char]0x43A = 'k'; [char]0x43B = 'l'; [char]0x43C = 'm'; [char]0x43D = 'n'
  [char]0x43E = 'o'; [char]0x43F = 'p'; [char]0x440 = 'r'; [char]0x441 = 's'; [char]0x442 = 't'; [char]0x443 = 'u'
  [char]0x444 = 'f'; [char]0x445 = 'kh'; [char]0x446 = 'ts'; [char]0x447 = 'ch'; [char]0x448 = 'sh'; [char]0x449 = 'shch'
  [char]0x44C = ''; [char]0x44E = 'iu'; [char]0x44F = 'ia'; [char]0x451 = 'io'; [char]0x44B = 'y'; [char]0x44D = 'e'; [char]0x44A = '' }
function Norm([string]$s) {
  if (-not $s) { return '' }
  $s = $s.Trim().ToLower() -replace 'ł', 'l'
  $sb = New-Object Text.StringBuilder
  foreach ($ch in $s.ToCharArray()) { if ($LibCyr.ContainsKey($ch)) { [void]$sb.Append($LibCyr[$ch]) } else { [void]$sb.Append($ch) } }
  ($sb.ToString().Normalize([Text.NormalizationForm]::FormD) -replace '\p{Mn}', '')
}
# Jeszcze luźniej, do porównań z literówkami: tylko litery i cyfry, sz = sh = s, w = v, y = i, podwójne litery raz.
$LibLoose = @(@('shch', 's'), @('szcz', 's'), @('sch', 's'), @('sh', 's'), @('sz', 's'), @('zh', 'z'), @('rz', 'z'),
  @('kh', 'h'), @('ch', 'h'), @('cz', 'c'), @('ts', 'c'), @('g', 'h'), @('ck', 'k'), @('q', 'k'), @('w', 'v'),
  @('x', 'ks'), @('y', 'i'), @('j', 'i'), @('ie', 'e'), @('ia', 'a'), @('iu', 'u'), @('io', 'o'), @('ii', 'i'))
$LibLooseCache = @{}
function Loose([string]$s) {
  if ($LibLooseCache.ContainsKey($s)) { return $LibLooseCache[$s] }
  $key = $s
  $s = (Norm $s) -replace '[^a-z0-9]', ''
  foreach ($p in $LibLoose) { $s = $s.Replace($p[0], $p[1]) }
  $s = $s -replace '(.)\1+', '$1'
  $LibLooseCache[$key] = $s
  $s
}
# Odległość edycyjna (ile liter zmienić). W C#: w PowerShellu setki porównań trwały sekundy.
if (-not ('LabLev' -as [type])) {
  try {
    Add-Type -TypeDefinition @'
public static class LabLev {
  public static int D(string a, string b) {
    if (a == b) return 0;
    if (a.Length == 0) return b.Length;
    if (b.Length == 0) return a.Length;
    // Zamiana dwóch sąsiednich liter („Gazteka”) to też jeden błąd.
    int[,] d = new int[a.Length + 1, b.Length + 1];
    for (int i = 0; i <= a.Length; i++) d[i, 0] = i;
    for (int j = 0; j <= b.Length; j++) d[0, j] = j;
    for (int i = 1; i <= a.Length; i++) {
      for (int j = 1; j <= b.Length; j++) {
        int c = a[i - 1] == b[j - 1] ? 0 : 1;
        int v = System.Math.Min(System.Math.Min(d[i - 1, j] + 1, d[i, j - 1] + 1), d[i - 1, j - 1] + c);
        if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1]) v = System.Math.Min(v, d[i - 2, j - 2] + 1);
        d[i, j] = v;
      }
    }
    return d[a.Length, b.Length];
  }
}
'@
  } catch { }
}
function Lev([string]$a, [string]$b) {
  if ('LabLev' -as [type]) { return [LabLev]::D($a, $b) }
  if ($a -eq $b) { return 0 }
  if (-not $a) { return $b.Length }
  if (-not $b) { return $a.Length }
  $prev = 0..$b.Length
  for ($i = 1; $i -le $a.Length; $i++) {
    $cur = @($i) + (1..$b.Length)
    for ($j = 1; $j -le $b.Length; $j++) {
      $cost = if ($a[$i - 1] -eq $b[$j - 1]) { 0 } else { 1 }
      $cur[$j] = [Math]::Min([Math]::Min($prev[$j] + 1, $cur[$j - 1] + 1), $prev[$j - 1] + $cost)
    }
    $prev = $cur
  }
  $prev[$b.Length]
}
# Nazwa bez wszystkich rozszerzeń: „logo.png.png” = „logo”, „koszt.txt.txt” = „koszt”.
function Base-Name([string]$name) {
  $n = $name
  while ($n -match '^(.+)\.[A-Za-z0-9]{1,5}$') { $n = $Matches[1] }
  $n.Trim()
}
# Czy nazwa (pliku albo folderu) to któreś ze słów? Literówki: 1 błąd na 5 liter. Słowo w środku
# nazwy też się liczy: „Logo gazetki” = logo, „moje zdjęcia” = zdjęcia, „Zdjęcia (2)” = zdjęcia.
function Like([string]$name, [string[]]$words) {
  $n = Loose (Base-Name $name)
  if (-not $n) { return $false }
  foreach ($w in $words) {
    $l = Loose $w
    if (-not $l) { continue }
    if ($n -eq $l -or ($l.Length -ge 4 -and $n.Contains($l))) { return $true }
    $tol = [Math]::Max(1, [int][Math]::Floor($l.Length / 5))
    if ([Math]::Abs($n.Length - $l.Length) -le $tol -and (Lev $n $l) -le $tol) { return $true }
    # Słowo z literówką w dłuższej nazwie: porównanie z każdym kawałkiem o długości słowa.
    if ($l.Length -ge 5 -and $n.Length -gt $l.Length -and $n.Length -le 40) {
      for ($k = 0; $k -le $n.Length - $l.Length; $k++) { if ((Lev $n.Substring($k, $l.Length) $l) -le $tol) { return $true } }
    }
  }
  $false
}
# Tekst z dowolnego pliku: Notatnik (UTF-8, UTF-16, ANSI), RTF (WordPad), DOCX (Word), ODT (Writer).
function Read-Any([string]$path) {
  try { $b = [IO.File]::ReadAllBytes($path) } catch {
    try { $fs = New-Object IO.FileStream($path, 'Open', 'Read', 'ReadWrite'); $b = New-Object byte[] $fs.Length; [void]$fs.Read($b, 0, $b.Length); $fs.Dispose() } catch { return '' }
  }
  if ($b.Length -ge 4 -and $b[0] -eq 0x50 -and $b[1] -eq 0x4B) {   # ZIP: docx albo odt
    try {
      Add-Type -AssemblyName System.IO.Compression
      $zip = New-Object IO.Compression.ZipArchive((New-Object IO.MemoryStream(, $b)), 'Read')
      $xml = ''
      foreach ($e in $zip.Entries) {
        if ($e.FullName -eq 'word/document.xml' -or $e.FullName -eq 'content.xml') {
          $r = New-Object IO.StreamReader($e.Open(), [Text.Encoding]::UTF8); $xml += $r.ReadToEnd(); $r.Dispose()
        }
      }
      $zip.Dispose()
      return ([Net.WebUtility]::HtmlDecode(($xml -replace '<(w:p|text:p)[ >]', "`n<`$1 " -replace '<[^>]+>', '')))
    } catch { return '' }
  }
  $t = ''
  if ($b.Length -ge 2 -and $b[0] -eq 0xFF -and $b[1] -eq 0xFE) { $t = [Text.Encoding]::Unicode.GetString($b, 2, $b.Length - 2) }
  elseif ($b.Length -ge 2 -and $b[0] -eq 0xFE -and $b[1] -eq 0xFF) { $t = [Text.Encoding]::BigEndianUnicode.GetString($b, 2, $b.Length - 2) }
  elseif ($b.Length -ge 3 -and $b[0] -eq 0xEF -and $b[1] -eq 0xBB -and $b[2] -eq 0xBF) { $t = [Text.Encoding]::UTF8.GetString($b, 3, $b.Length - 3) }
  else { try { $t = (New-Object Text.UTF8Encoding $false, $true).GetString($b) } catch { $t = [Text.Encoding]::GetEncoding(1250).GetString($b) } }
  if ($t.StartsWith('{\rtf')) {   # RTF: \uN? to litery, reszta poleceń znika
    $t = [regex]::Replace($t, '\\u(-?\d+)\??', { param($m) [string][char]([int]$m.Groups[1].Value -band 0xFFFF) })
    $t = [regex]::Replace($t, "\\'([0-9a-fA-F]{2})", { param($m) [Text.Encoding]::GetEncoding(1250).GetString([byte[]]@([Convert]::ToByte($m.Groups[1].Value, 16))) })
    $t = $t -replace '\\par[d]?\b', "`n" -replace '\{\\\*[^{}]*\}', '' -replace '\\[a-z]+-?\d* ?', '' -replace '[{}]', ''
  }
  $t
}
# Wszystkie liczby w tekście. „1 538 zł”, „1.538”, „1538,00” i „=1538” dają 1538.
function Numbers([string]$text) {
  $t = $text -replace '(?<=\d)[ \u00A0\u202F\u2009](?=\d{3}(\D|$))', '' -replace '(?<=\d)\.(?=\d{3}(\D|$))', ''
  @([regex]::Matches($t, '\d+') | ForEach-Object { [long]$_.Value })
}
# Litera odpowiedzi A/B/C/D, także cyrylicą (А, В, С wyglądają tak samo) i małą literą.
function Letter([string]$s) {
  $s = $s.Trim()
  $map = @{ [char]0x410 = 'A'; [char]0x430 = 'A'; [char]0x412 = 'B'; [char]0x432 = 'B'; [char]0x421 = 'C'; [char]0x441 = 'C' }
  if (-not $s) { return '' }
  $c = $s[0]
  if ($map.ContainsKey($c)) { return $map[$c] }
  $u = ([string]$c).ToUpper()
  if ('ABCD'.Contains($u)) { return $u }
  ''
}
# Pliki w folderze i podfolderach, bez błędów przy plikach otwartych albo bez dostępu.
function Files([string]$root) {
  if (-not $root -or -not (Test-Path -LiteralPath $root)) { return @() }
  @(Get-ChildItem -LiteralPath $root -File -Recurse -Force -ErrorAction SilentlyContinue)
}
function Dirs([string]$root) {
  if (-not $root -or -not (Test-Path -LiteralPath $root)) { return @() }
  @(Get-ChildItem -LiteralPath $root -Directory -Recurse -Force -ErrorAction SilentlyContinue)
}
# Foldery ucznia, w których mógł coś zapisać: pulpit, Dokumenty, Obrazy, Pobrane (Paint i Notatnik
# zapisują domyślnie w Obrazach i Dokumentach).
function Student-Roots([string]$profile) {
  @('Desktop', 'Documents', 'Pictures', 'Downloads') | ForEach-Object { Join-Path $profile $_ } | Where-Object { Test-Path -LiteralPath $_ }
}
function Sha([string]$path) {
  try {
    $fs = New-Object IO.FileStream($path, 'Open', 'Read', 'ReadWrite')
    try { $h = [Security.Cryptography.SHA256]::Create().ComputeHash($fs) } finally { $fs.Dispose() }
    -join ($h[0..7] | ForEach-Object { $_.ToString('x2') })
  } catch { '' }
}
# Obrazek z rysunkiem? Zmniejszony do 64×64: cienka linia ołówkiem też zmienia kolor pikseli.
# Pusty (jeden kolor) = $false. Plik, którego nie da się otworzyć, liczy się jako rysunek.
function Has-Drawing([string]$path) {
  Add-Type -AssemblyName System.Drawing
  try {
    $ms = New-Object IO.MemoryStream(, [IO.File]::ReadAllBytes($path))
    $img = [Drawing.Image]::FromStream($ms)
  } catch { return $true }
  try {
    $small = New-Object Drawing.Bitmap 64, 64
    $g = [Drawing.Graphics]::FromImage($small)
    $g.InterpolationMode = [Drawing.Drawing2D.InterpolationMode]::HighQualityBilinear
    $g.DrawImage($img, 0, 0, 64, 64)
    $g.Dispose()
    $first = $small.GetPixel(0, 0).ToArgb()
    for ($x = 0; $x -lt 64; $x++) { for ($y = 0; $y -lt 64; $y++) { if ($small.GetPixel($x, $y).ToArgb() -ne $first) { $small.Dispose(); return $true } } }
    $small.Dispose()
    $false
  } finally { $img.Dispose(); $ms.Dispose() }
}
# Skróty (.lnk) w folderze i podfolderach: plik, cel, argumenty.
function Shortcuts-In([string]$root) {
  $sh = New-Object -ComObject WScript.Shell
  foreach ($f in @(Get-ChildItem -LiteralPath $root -Filter '*.lnk' -File -Recurse -Force -ErrorAction SilentlyContinue)) {
    $t = ''; $a = ''
    try { $l = $sh.CreateShortcut($f.FullName); $t = [string]$l.TargetPath; $a = [string]$l.Arguments } catch { }
    [pscustomobject]@{ File = $f; Target = $t; Args = $a }
  }
}
# Punkt sprawdzania, który nigdy nie przerywa całego Check: błąd w jednym punkcie = brak punktu.
# Liczy się ostatnia wartość: przypadkowy dodatkowy wynik w środku nie daje punktu.
function Try-Point([scriptblock]$test) {
  try { $r = @(& $test); if ($r.Count) { [bool]$r[-1] } else { $false } } catch { $false }
}
# Quiz w pliku tekstowym: pytania „1. …”, pod każdym „Odpowiedź:”. Zwraca liczbę dobrych odpowiedzi
# (-1: pliku nie da się odczytać). $answers: litery A/B/C; $options: słowa każdej odpowiedzi.
# Przyjmuje literę małą, cyrylicą, w nawiasie, w następnej linii, słowo zamiast litery
# i wszystkie odpowiedzi w jednej linii („1B 2A 3C”, „1-b, 2-a”).
function Score-Quiz([string]$path, [string[]]$answers, $options) {
  try {
    $lines = @((Read-Any $path) -split "\r?\n")
    $got = @{}
    $q = 0
    $wait = $false   # „Odpowiedź:” bez litery: litera może być w następnej linii
    $Lx = '[A-Da-dАВСавс]'   # nie $L: PowerShell nie odróżnia $L od $l (pętla po liniach)
    # Litera („B”, „b)”, „(c)”, „B) Paint”) albo słowo z odpowiedzi („Paint”, „zostaje”).
    function Answer-From([string]$t, [int]$q) {
      $t = $t.Trim()
      if ($t -match "^\(?$Lx\)?(\s|[\.\):,;!]|$)") { return [string](Letter $t.TrimStart('(')) }
      for ($i = 0; $i -lt @($options[$q - 1]).Count; $i++) { if (Like $t @($options[$q - 1][$i])) { return [string]'ABCD'[$i] } }
      ''
    }
    foreach ($l in $lines) {
      $n = Norm $l
      if ($l -match "^\s*([1-$($answers.Count)])\s*[\.\)]") {
        $k = [int]$Matches[1]
        if ($n -match '[a-z]{4,}') { $q = $k; $wait = $false; continue }
      }
      if (-not $q -or $got.ContainsKey($q)) { continue }
      if ($l -match "^\s*$Lx\)\s*\S.*\s$Lx\)\s*\S") { continue }   # linia A) … B) … C) z pliku
      $ans = ''
      if ($n -match '^\s*odp') {
        $rest = if ($l -match '[:\-=]') { $l.Substring($l.IndexOfAny([char[]]':-=') + 1) } else { $l -replace '^\s*\S+', '' }
        if (-not $rest.Trim()) { $wait = $true; continue }
        $ans = Answer-From $rest $q
      } elseif ($wait -and $l.Trim()) {
        $wait = $false
        $ans = Answer-From $l $q
      } elseif ($l -match "^\s*\(?$Lx\)?\s*[\.\):]?\s*$") {
        $ans = [string](Letter ($l.Trim().TrimStart('(')))
      }
      if ($ans) { $got[$q] = $ans }
    }
    # Odpowiedzi w jednej linii albo na końcu: „1B 2A 3C”, „1-b”, „4) B”.
    foreach ($l in $lines) {
      if ((Norm $l) -match '[a-z]{4,}') { continue }
      foreach ($m in [regex]::Matches($l, "(?<!\d)([1-$($answers.Count)])\s*[\.\):\-=]?\s*\(?([A-Da-dАВСавс])(?![A-Za-z])")) {
        $k = [int]$m.Groups[1].Value
        if (-not $got.ContainsKey($k)) { $got[$k] = Letter $m.Groups[2].Value }
      }
    }
    $n = 0
    for ($i = 1; $i -le $answers.Count; $i++) { if ($got[$i] -eq $answers[$i - 1]) { $n++ } }
    $n
  } catch { -1 }
}

# Prawdziwy format pliku po zawartości (nie po rozszerzeniu): odt, docx, pdf, rtf, doc, zip, txt.
function Doc-Format([string]$path) {
  try {
    $fs = New-Object IO.FileStream($path, 'Open', 'Read', 'ReadWrite')
    try {
      $head = New-Object byte[] 8; [void]$fs.Read($head, 0, 8)
      if ($head[0] -eq 0x25 -and $head[1] -eq 0x50 -and $head[2] -eq 0x44 -and $head[3] -eq 0x46) { return 'pdf' }
      if ($head[0] -eq 0x7B -and $head[1] -eq 0x5C -and $head[2] -eq 0x72) { return 'rtf' }
      if ($head[0] -eq 0xD0 -and $head[1] -eq 0xCF) { return 'doc' }
      # Obrazki, dźwięki, programy: nie są dokumentem tekstowym.
      if (($head[0] -eq 0xFF -and $head[1] -eq 0xD8) -or ($head[0] -eq 0x89 -and $head[1] -eq 0x50) -or ($head[0] -eq 0x47 -and $head[1] -eq 0x49) -or
          ($head[0] -eq 0x42 -and $head[1] -eq 0x4D) -or ($head[0] -eq 0x4D -and $head[1] -eq 0x5A) -or ($head[0] -eq 0x52 -and $head[1] -eq 0x49) -or
          ($head[0] -eq 0x4C -and $head[1] -eq 0x00)) { return 'bin' }
      if ($head[0] -eq 0x50 -and $head[1] -eq 0x4B) {
        $fs.Position = 0
        Add-Type -AssemblyName System.IO.Compression
        $zip = New-Object IO.Compression.ZipArchive($fs, 'Read', $true)
        try {
          $names = @($zip.Entries | ForEach-Object { $_.FullName })
          if ($names -contains 'word/document.xml') { return 'docx' }
          if ($names -contains 'content.xml') { return 'odt' }
          return 'zip'
        } finally { $zip.Dispose() }
      }
      return 'txt'
    } finally { $fs.Dispose() }
  } catch { '' }
}
function Zip-Xml([string]$path, [string]$entry) {
  try {
    Add-Type -AssemblyName System.IO.Compression
    $fs = New-Object IO.FileStream($path, 'Open', 'Read', 'ReadWrite')
    $zip = New-Object IO.Compression.ZipArchive($fs, 'Read')
    try {
      $e = $zip.GetEntry($entry)
      if (-not $e) { return $null }
      $r = New-Object IO.StreamReader($e.Open(), [Text.Encoding]::UTF8)
      $x = New-Object Xml.XmlDocument
      $x.LoadXml($r.ReadToEnd()); $r.Dispose()
      $x
    } finally { $zip.Dispose(); $fs.Dispose() }
  } catch { $null }
}
function Attr($node, [string]$local) {
  foreach ($a in @($node.Attributes)) { if ($a.LocalName -eq $local) { return $a.Value } }
  ''
}
# Rodzaj numeracji: bullet (punkty), number (1, 2, 3; także I, i), letter (a, b, c; A, B), none.
function Num-Kind([string]$fmt) {
  switch -regex ($fmt) {
    '^(bullet)$' { return 'bullet' }
    '^(a|A|lowerLetter|upperLetter)$' { return 'letter' }
    '^(1|i|I|decimal|decimalZero|lowerRoman|upperRoman)$' { return 'number' }
    default { return 'none' }
  }
}
# Akapity dokumentu: Text, Level (0 = poza listą, 1, 2… = poziom listy), Kind, Indent (wcięcie bez
# listy: tabulator albo margines). ODT (Writer) i DOCX (Word, także zapisany przez Writer).
function Doc-Paragraphs([string]$path) {
  $out = New-Object Collections.ArrayList
  $fmt = Doc-Format $path
  if ($fmt -eq 'odt') {
    $content = Zip-Xml $path 'content.xml'
    if (-not $content) { return @() }
    $levels = @{}   # nazwa stylu listy -> poziom -> rodzaj
    $margin = @{}   # styl akapitu -> wcięcie
    foreach ($doc in @($content, (Zip-Xml $path 'styles.xml'))) {
      if (-not $doc) { continue }
      foreach ($ls in @($doc.GetElementsByTagName('*') | Where-Object { $_.LocalName -eq 'list-style' })) {
        $m = @{}
        foreach ($lv in @($ls.ChildNodes | Where-Object { $_.LocalName -like 'list-level-style-*' })) {
          $k = if ($lv.LocalName -eq 'list-level-style-bullet') { 'bullet' } elseif ($lv.LocalName -eq 'list-level-style-number') { Num-Kind (Attr $lv 'num-format') } else { 'none' }
          $m[[int](Attr $lv 'level')] = $k
        }
        $levels[(Attr $ls 'name')] = $m
      }
      foreach ($ps in @($doc.GetElementsByTagName('*') | Where-Object { $_.LocalName -eq 'style' -and (Attr $_ 'family') -eq 'paragraph' })) {
        $pp = @($ps.ChildNodes | Where-Object { $_.LocalName -eq 'paragraph-properties' })
        if ($pp.Count) {
          $ml = Attr $pp[0] 'margin-left'
          if ($ml -match '^([\d.]+)(cm|in|mm|pt)') { $v = [double]$Matches[1]; $cm = switch ($Matches[2]) { 'in' { $v * 2.54 } 'mm' { $v / 10 } 'pt' { $v / 28.35 } default { $v } }; $margin[(Attr $ps 'name')] = $cm -ge 0.4 }
          $lsn = Attr $ps 'list-style-name'
          if ($lsn) { $margin['list:' + (Attr $ps 'name')] = $lsn }
        }
      }
    }
    function Odt-Text($node) {
      $sb = New-Object Text.StringBuilder
      foreach ($c in @($node.ChildNodes)) {
        if ($c.NodeType -eq 'Text' -or $c.NodeType -eq 'SignificantWhitespace') { [void]$sb.Append($c.Value) }
        elseif ($c.LocalName -eq 'tab') { [void]$sb.Append("`t") }
        elseif ($c.LocalName -eq 's') { [void]$sb.Append(' ') }
        elseif ($c.LocalName -eq 'line-break') { [void]$sb.Append("`n") }
        elseif ($c.LocalName -in @('span', 'a', 'bookmark-ref', 'ruby')) { [void]$sb.Append((Odt-Text $c)) }
      }
      $sb.ToString()
    }
    function Odt-Walk($node, [int]$level, [string]$style) {
      foreach ($c in @($node.ChildNodes)) {
        if ($c.LocalName -eq 'list') {
          $st = Attr $c 'style-name'; if (-not $st) { $st = $style }
          foreach ($item in @($c.ChildNodes | Where-Object { $_.LocalName -in @('list-item', 'list-header') })) { Odt-Walk $item ($level + 1) $st }
        } elseif ($c.LocalName -in @('p', 'h')) {
          $t = Odt-Text $c
          $pst = Attr $c 'style-name'
          $lvl = $level; $kind = 'none'; $st = $style
          if (-not $lvl -and $margin['list:' + $pst]) { $lvl = 1; $st = $margin['list:' + $pst] }   # lista przez styl akapitu
          if ($lvl) { $m = $levels[$st]; if ($m -and $m.ContainsKey($lvl)) { $kind = $m[$lvl] } elseif ($m -and $m.ContainsKey(1)) { $kind = $m[1] } else { $kind = 'number' } }
          [void]$out.Add([pscustomobject]@{ Text = $t; Level = $lvl; Kind = $kind; Indent = ($t -match '^\t') -or [bool]$margin[$pst] })
        } elseif ($c.LocalName -in @('section', 'body', 'text', 'table', 'table-row', 'table-cell', 'frame', 'text-box')) {
          Odt-Walk $c $level $style
        }
      }
    }
    Odt-Walk $content.DocumentElement 0 ''
  } elseif ($fmt -eq 'docx') {
    $docx = Zip-Xml $path 'word/document.xml'
    if (-not $docx) { return @() }
    $num = Zip-Xml $path 'word/numbering.xml'
    $abs = @{}; $nums = @{}
    if ($num) {
      foreach ($a in @($num.GetElementsByTagName('*') | Where-Object { $_.LocalName -eq 'abstractNum' })) {
        $m = @{}
        foreach ($lv in @($a.ChildNodes | Where-Object { $_.LocalName -eq 'lvl' })) {
          $nf = @($lv.ChildNodes | Where-Object { $_.LocalName -eq 'numFmt' })
          $m[[int](Attr $lv 'ilvl')] = if ($nf.Count) { Num-Kind (Attr $nf[0] 'val') } else { 'none' }
        }
        $abs[(Attr $a 'abstractNumId')] = $m
      }
      foreach ($n in @($num.GetElementsByTagName('*') | Where-Object { $_.LocalName -eq 'num' })) {
        $an = @($n.ChildNodes | Where-Object { $_.LocalName -eq 'abstractNumId' })
        if ($an.Count) { $nums[(Attr $n 'numId')] = $abs[(Attr $an[0] 'val')] }
      }
    }
    foreach ($p in @($docx.GetElementsByTagName('*') | Where-Object { $_.LocalName -eq 'p' })) {
      $sb = New-Object Text.StringBuilder
      foreach ($r in @($p.GetElementsByTagName('*') | Where-Object { $_.LocalName -in @('t', 'tab') })) { if ($r.LocalName -eq 'tab' -and $r.ParentNode.LocalName -eq 'r') { [void]$sb.Append("`t") } elseif ($r.LocalName -eq 't') { [void]$sb.Append($r.InnerText) } }
      $t = $sb.ToString()
      $lvl = 0; $kind = 'none'; $ind = $t -match '^\t'
      $np = @($p.GetElementsByTagName('*') | Where-Object { $_.LocalName -eq 'numPr' })
      if ($np.Count) {
        $il = @($np[0].ChildNodes | Where-Object { $_.LocalName -eq 'ilvl' }); $ni = @($np[0].ChildNodes | Where-Object { $_.LocalName -eq 'numId' })
        $i = if ($il.Count) { [int](Attr $il[0] 'val') } else { 0 }
        $id = if ($ni.Count) { Attr $ni[0] 'val' } else { '' }
        if ($id -and $id -ne '0') {
          $lvl = $i + 1
          $m = $nums[$id]
          $kind = if ($m -and $m.ContainsKey($i)) { $m[$i] } else { 'number' }
        }
      }
      $in = @($p.GetElementsByTagName('*') | Where-Object { $_.LocalName -eq 'ind' })
      if ($in.Count) { $left = Attr $in[0] 'left'; if (-not $left) { $left = Attr $in[0] 'start' }; if ($left -match '^\d+$' -and [int]$left -ge 230) { $ind = $true } }
      [void]$out.Add([pscustomobject]@{ Text = $t; Level = $lvl; Kind = $kind; Indent = $ind })
    }
  } else {
    foreach ($l in @((Read-Any $path) -split "\r?\n")) { [void]$out.Add([pscustomobject]@{ Text = $l; Level = 0; Kind = 'none'; Indent = $l -match '^(\t| {2,})' }) }
  }
  # Lista wpisana ręcznie („- śpiwór”, „1. Pobudka”, „a) Słuchamy…”): Manual = rodzaj.
  foreach ($p in $out) {
    $m = 'none'
    if (-not $p.Level) {
      $t = $p.Text.TrimStart()
      if ($t -match '^[•\-\*–—·»>✓▪■●◦]\s*\S') { $m = 'bullet' }
      elseif ($t -match '^\d{1,2}\s*[\.\)]\s*\S') { $m = 'number' }
      elseif ($t -match '^[a-zA-Z]\s*[\.\)]\s+\S' -and $t -notmatch '^[a-zA-Z]\.\S') { $m = 'letter' }
    }
    $p | Add-Member -NotePropertyName Manual -NotePropertyValue $m
  }
  @($out)
}
