# Self-test of the Obóz lesson (grade 6) on a test computer: for each made-up student it runs
# Clean Up, Prepare, writes that student's documents (ODT and DOCX with real Writer/Word lists,
# hand-typed lists, wrong list kinds, files in Documents), runs Check and compares the points.
# Last line: "test oboz: N/M ok".
#INCLUDE oboz/_head.ps1 AS $Head
#INCLUDE oboz/1-przygotuj.ps1 AS $Prepare
#INCLUDE oboz/2-sprawdz.ps1 AS $Check
#INCLUDE oboz/3-sprzatnij.ps1 AS $Clean
. $Head
Add-Type -AssemblyName System.IO.Compression
$docs = Join-Path $hp 'Documents'
$utf8 = New-Object Text.UTF8Encoding $false
function Esc([string]$t) { [Security.SecurityElement]::Escape($t) }
function Zip([string]$path, [hashtable]$entries) {
  [void][IO.Directory]::CreateDirectory((Split-Path $path))
  if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Force }
  $fs = [IO.File]::Open($path, 'Create')
  $zip = New-Object IO.Compression.ZipArchive($fs, 'Create')
  foreach ($k in $entries.Keys) {
    $w = New-Object IO.StreamWriter($zip.CreateEntry($k).Open(), $utf8); $w.Write($entries[$k]); $w.Dispose()
  }
  $zip.Dispose(); $fs.Dispose()
}
# Document lines: "B:text" bullet, "N:text" numbers, "A:text" letters, "M1:text"/"M2:text" multilevel
# (numbers, then bullets one level deeper), "P:text" plain paragraph, "T:text" plain with a tab before.
$StdLines = @('P:PLAN OBOZU', 'P:Co zabrać:') + ($Pack | ForEach-Object { "B:$_" }) + @('P:Plan dnia:') + ($Day | ForEach-Object { "N:$_" }) +
  @('P:Grupy:', 'M1:Wilki', 'M2:Ania', 'M2:Bartek', 'M1:Sowy', 'M2:Ola', 'M2:Kuba', 'P:Zasady:') + ($Rules | ForEach-Object { "A:$_" })
function Odt([string]$path, [string[]]$lines) {
  $styles = @{ B = 'LB'; N = 'LN'; A = 'LA'; M1 = 'LM'; M2 = 'LM' }
  $sb = New-Object Text.StringBuilder
  $open = ''; $deep = $false
  foreach ($l in $lines) {
    $k, $t = $l -split ':', 2
    $style = $styles[$k]
    if ($open -and $style -ne $open) { if ($deep) { [void]$sb.Append('</text:list></text:list-item>') }; [void]$sb.Append('</text:list>'); $open = ''; $deep = $false }
    if ($style -and -not $open) { [void]$sb.Append("<text:list text:style-name=`"$style`">"); $open = $style }
    if ($k -eq 'M2') {
      if (-not $deep) { $sb.Length -= '</text:list-item>'.Length; [void]$sb.Append('<text:list>'); $deep = $true }
      [void]$sb.Append("<text:list-item><text:p>$(Esc $t)</text:p></text:list-item>")
      continue
    }
    if ($deep) { [void]$sb.Append('</text:list></text:list-item>'); $deep = $false }
    if ($style) { [void]$sb.Append("<text:list-item><text:p>$(Esc $t)</text:p></text:list-item>") }
    elseif ($k -eq 'T') { [void]$sb.Append("<text:p><text:tab/>$(Esc $t)</text:p>") }
    else { [void]$sb.Append("<text:p>$(Esc $t)</text:p>") }
  }
  if ($open) { if ($deep) { [void]$sb.Append('</text:list></text:list-item>') }; [void]$sb.Append('</text:list>') }
  $x = '<?xml version="1.0" encoding="UTF-8"?><office:document-content xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0" xmlns:style="urn:oasis:names:tc:opendocument:xmlns:style:1.0"><office:automatic-styles>' +
    '<text:list-style style:name="LB"><text:list-level-style-bullet text:level="1" text:bullet-char="•"/></text:list-style>' +
    '<text:list-style style:name="LN"><text:list-level-style-number text:level="1" style:num-format="1"/></text:list-style>' +
    '<text:list-style style:name="LA"><text:list-level-style-number text:level="1" style:num-format="a"/></text:list-style>' +
    '<text:list-style style:name="LM"><text:list-level-style-number text:level="1" style:num-format="1"/><text:list-level-style-bullet text:level="2" text:bullet-char="◦"/></text:list-style>' +
    '</office:automatic-styles><office:body><office:text>' + $sb.ToString() + '</office:text></office:body></office:document-content>'
  Zip $path @{ 'mimetype' = 'application/vnd.oasis.opendocument.text'; 'content.xml' = $x }
}
function Docx([string]$path, [string[]]$lines) {
  $ids = @{ B = @(1, 0); N = @(2, 0); A = @(3, 0); M1 = @(4, 0); M2 = @(4, 1) }
  $sb = New-Object Text.StringBuilder
  foreach ($l in $lines) {
    $k, $t = $l -split ':', 2
    $pr = if ($ids[$k]) { "<w:pPr><w:numPr><w:ilvl w:val=`"$($ids[$k][1])`"/><w:numId w:val=`"$($ids[$k][0])`"/></w:numPr></w:pPr>" } else { '' }
    $tab = if ($k -eq 'T') { '<w:tab/>' } else { '' }
    [void]$sb.Append("<w:p>$pr<w:r>$tab<w:t>$(Esc $t)</w:t></w:r></w:p>")
  }
  $w = 'xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"'
  $lvl = { param($i, $f) "<w:lvl w:ilvl=`"$i`"><w:numFmt w:val=`"$f`"/></w:lvl>" }
  $num = "<?xml version=`"1.0`"?><w:numbering $w>" +
    "<w:abstractNum w:abstractNumId=`"10`">$(& $lvl 0 'bullet')</w:abstractNum>" +
    "<w:abstractNum w:abstractNumId=`"20`">$(& $lvl 0 'decimal')</w:abstractNum>" +
    "<w:abstractNum w:abstractNumId=`"30`">$(& $lvl 0 'lowerLetter')</w:abstractNum>" +
    "<w:abstractNum w:abstractNumId=`"40`">$(& $lvl 0 'decimal')$(& $lvl 1 'bullet')</w:abstractNum>" +
    '<w:num w:numId="1"><w:abstractNumId w:val="10"/></w:num><w:num w:numId="2"><w:abstractNumId w:val="20"/></w:num>' +
    '<w:num w:numId="3"><w:abstractNumId w:val="30"/></w:num><w:num w:numId="4"><w:abstractNumId w:val="40"/></w:num></w:numbering>'
  Zip $path @{ 'word/document.xml' = "<?xml version=`"1.0`"?><w:document $w><w:body>$($sb.ToString())</w:body></w:document>"; 'word/numbering.xml' = $num }
}
function Pdf([string]$path) { [void][IO.Directory]::CreateDirectory((Split-Path $path)); [IO.File]::WriteAllText($path, "%PDF-1.4`n% plan obozu`n1 0 obj << >> endobj`n%%EOF`n", [Text.Encoding]::ASCII) }
function Txt([string]$path, [string[]]$lines) { [void][IO.Directory]::CreateDirectory((Split-Path $path)); [IO.File]::WriteAllText($path, ($lines -join "`r`n"), $utf8) }
function Quiz([string[]]$answers, [string]$tail = '') {
  $k = 0
  $out = foreach ($l in ([IO.File]::ReadAllText($quiz) -split "\r?\n")) {
    if ($l -match '^\s*Odpowiedź:' -and $k -lt $answers.Count) { $l.TrimEnd() + ' ' + $answers[$k]; $k++ } else { $l }
  }
  Txt $quiz (@($out) + $tail)
}
function Riddle([string]$ext) { Rename-Item -LiteralPath (Join-Path $mat $Riddle) ($Riddle + $ext) }
# Hand-typed lists, as a student types them without the list buttons.
$Manual = @('P:PLAN OBOZU', 'P:Co zabrać:') + ($Pack | ForEach-Object { "P:- $_" }) + @('P:Plan dnia:') + (1..6 | ForEach-Object { "P:$_. $($Day[$_ - 1])" }) +
  @('P:Grupy:', 'P:Wilki', 'T:Ania', 'T:Bartek', 'P:Sowy', 'T:Ola', 'T:Kuba', 'P:Zasady:', "P:a) $($Rules[0])", "P:b) $($Rules[1])", "P:c) $($Rules[2])")
$right = @('A', 'B', 'C', 'A', 'B')
$O = { Join-Path $desk 'Obóz' }

$cases = @(
  @{ n = 'nothing done'; w = 0; q = 0; do = { } },
  @{ n = 'perfect'; w = 9; q = 5; do = {
      Odt (Join-Path (& $O) 'plan obozu.odt') $StdLines; Docx (Join-Path (& $O) 'plan obozu.docx') $StdLines; Pdf (Join-Path (& $O) 'plan obozu.pdf')
      Riddle '.pdf'; Quiz $right } },
  @{ n = 'hand-typed lists, tabs for groups'; w = 9; q = 5; note = 'ręcznie'; do = {
      Odt (Join-Path (& $O) 'plan obozu.odt') $Manual; Docx (Join-Path (& $O) 'plan obozu.docx') $Manual; Pdf (Join-Path (& $O) 'plan obozu.pdf')
      Riddle '.pdf'; Quiz $right } },
  @{ n = 'saved in Documents, odd names, Cyrillic answers'; w = 9; q = 5; note = 'Dokumentach'; do = {
      [void][IO.Directory]::CreateDirectory((Join-Path $desk 'oboz'))
      Odt (Join-Path $docs 'Bez nazwy 1.odt') $StdLines; Docx (Join-Path $desk 'plan.docx') $StdLines; Pdf (Join-Path $docs 'plan obozu.pdf')
      Riddle '.PDF'; Quiz @('а', 'в', 'с', 'А', 'В') } },
  @{ n = 'wrong list kinds, flat groups, wrong answers'; w = 6; q = 1; note = 'zasady'; do = {
      $bad = @('P:Co zabrać:') + ($Pack | ForEach-Object { "B:$_" }) + @('P:Plan dnia:') + ($Day | ForEach-Object { "B:$_" }) +
        @('P:Grupy:', 'N:Wilki', 'N:Ania', 'N:Bartek', 'N:Sowy', 'N:Ola', 'N:Kuba', 'P:Zasady:') + ($Rules | ForEach-Object { "N:$_" })
      Odt (Join-Path (& $O) 'plan obozu.odt') $bad; Docx (Join-Path (& $O) 'plan obozu.docx') $bad; Pdf (Join-Path (& $O) 'plan obozu.pdf')
      Riddle '.pdf'; Quiz @('C', 'C', 'C', 'C', 'C') } },
  @{ n = 'only Notepad, riddle as .txt'; w = 5; q = 0; note = 'rozszerzenie .txt'; do = {
      Txt (Join-Path (& $O) 'plan obozu.txt') ($Manual | ForEach-Object { ($_ -replace '^P:', '') -replace '^T:', "`t" })
      Riddle '.txt' } },
  @{ n = 'Word file only, no ODT'; w = 8; q = 5; do = {
      Docx (Join-Path (& $O) 'plan obozu.docx') $StdLines; Pdf (Join-Path (& $O) 'plan obozu.pdf'); Riddle '.pdf'; Quiz $right } },
  @{ n = 'answers in one line'; w = 9; q = 5; do = {
      Odt (Join-Path (& $O) 'plan obozu.odt') $StdLines; Docx (Join-Path (& $O) 'plan obozu.docx') $StdLines; Pdf (Join-Path (& $O) 'plan obozu.pdf')
      Riddle '.pdf'; Txt $quiz @([IO.File]::ReadAllText($quiz), '1a 2b 3c 4a 5b') } }
)

$ok = 0
$fail = @()
foreach ($t in $cases) {
  try {
    foreach ($x in @((Join-Path $docs 'Bez nazwy 1.odt'), (Join-Path $docs 'plan obozu.pdf'), (Join-Path $desk 'plan.docx'))) { Remove-Item -LiteralPath $x -Force -ErrorAction SilentlyContinue }
    & $Clean | Out-Null
    & $Prepare | Out-Null
    & $t.do
    $out = ((& $Check) | Out-String).Trim()
  } catch { $out = 'ERROR: ' + $_.Exception.Message }
  $w = -1; $q = -1
  if ($out -match 'wynik:\s*(\d+)/9') { $w = [int]$Matches[1] }
  if ($out -match 'quiz:\s*(\d+)/5') { $q = [int]$Matches[1] }
  $good = $w -eq $t.w -and $q -eq $t.q
  if ($t.note -and $out -notmatch [regex]::Escape($t.note)) { $good = $false }
  if ($good) { $ok++; Write-Output "ok    $($t.n)" }
  else { $fail += $t.n; Write-Output "FAIL  $($t.n): expected $($t.w)/9 quiz $($t.q)/5$(if ($t.note) { ", note '$($t.note)'" })`n      got: $out" }
}
foreach ($x in @((Join-Path $docs 'Bez nazwy 1.odt'), (Join-Path $docs 'plan obozu.pdf'), (Join-Path $desk 'plan.docx'))) { Remove-Item -LiteralPath $x -Force -ErrorAction SilentlyContinue }
& $Clean | Out-Null
Write-Output "test oboz: $ok/$($cases.Count) ok$(if ($fail.Count) { ' | FAIL: ' + ($fail -join '; ') })"
