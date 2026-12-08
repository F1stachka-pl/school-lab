# Self-test of the Gazetka lesson on a test computer: for each made-up student it runs Clean Up,
# Prepare, does that student's work on the student desktop, runs Check and compares the points
# with what the student should get. Last line: "test gazetka: N/M ok".
#INCLUDE gazetka/_head.ps1 AS $Head
#INCLUDE gazetka/1-przygotuj.ps1 AS $Prepare
#INCLUDE gazetka/2-sprawdz.ps1 AS $Check
#INCLUDE gazetka/3-sprzatnij.ps1 AS $Clean
. $Head
Add-Type -AssemblyName System.Drawing, System.IO.Compression
$docs = Join-Path $hp 'Documents'
$pics = Join-Path $hp 'Pictures'
$utf8 = New-Object Text.UTF8Encoding $false

function Txt([string]$path, [string]$text, [string]$enc = 'utf8') {
  [void][IO.Directory]::CreateDirectory((Split-Path $path))
  $e = switch ($enc) { 'ansi' { [Text.Encoding]::GetEncoding(1250) } 'utf16' { [Text.Encoding]::Unicode } 'bom' { New-Object Text.UTF8Encoding $true } default { $utf8 } }
  [IO.File]::WriteAllText($path, $text, $e)
}
# Drawing: 'pencil' = one black line on white (2 colours), 'blank' = white only, 'color' = shapes.
function Img([string]$path, [string]$kind = 'color') {
  [void][IO.Directory]::CreateDirectory((Split-Path $path))
  $bmp = New-Object Drawing.Bitmap 500, 350
  $g = [Drawing.Graphics]::FromImage($bmp)
  $g.Clear([Drawing.Color]::White)
  if ($kind -eq 'pencil') { $g.DrawLine([Drawing.Pens]::Black, 40, 40, 300, 200) }
  if ($kind -eq 'color') { $g.FillEllipse([Drawing.Brushes]::Red, 50, 50, 200, 150); $g.DrawString('GAZETKA', (New-Object Drawing.Font 'Arial', 30), [Drawing.Brushes]::Blue, 60, 220) }
  $g.Dispose()
  $bmp.Save($path, [Drawing.Imaging.ImageFormat]::Png)
  $bmp.Dispose()
}
function Lnk([string]$path, [string]$target, [string]$arguments = '') {
  $s = (New-Object -ComObject WScript.Shell).CreateShortcut($path)
  $s.TargetPath = $target
  if ($arguments) { $s.Arguments = $arguments }
  $s.Save()
}
function Docx([string]$path, [string]$text) {
  if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Force }
  $fs = [IO.File]::Open($path, 'Create')
  $zip = New-Object IO.Compression.ZipArchive($fs, 'Create')
  $e = $zip.CreateEntry('word/document.xml')
  $w = New-Object IO.StreamWriter($e.Open(), $utf8)
  $w.Write('<?xml version="1.0"?><w:document xmlns:w="x"><w:body><w:p><w:r><w:t>' + [Net.WebUtility]::HtmlEncode($text) + '</w:t></w:r></w:p></w:body></w:document>')
  $w.Dispose(); $zip.Dispose(); $fs.Dispose()
}
# Answers into the desktop quiz: the n-th "Odpowiedź:" line gets the n-th answer.
# An answer starting with "\n" goes to the next line.
function Quiz([string[]]$answers, [string]$path = $quiz, [string]$tail = '') {
  $lines = [IO.File]::ReadAllText($quiz) -split "\r?\n"
  $k = 0
  $out = foreach ($l in $lines) {
    if ($l -match '^\s*Odpowiedź:' -and $k -lt $answers.Count) {
      $a = $answers[$k]; $k++
      if ($a.StartsWith("\n")) { $l; $a.Substring(2) } else { $l.TrimEnd() + ' ' + $a }
    } else { $l }
  }
  Txt $path ((@($out) -join "`r`n") + $tail)
}
function Mk([string]$p) { [void][IO.Directory]::CreateDirectory($p); $p }
function Mv([string]$from, [string]$to) { [void][IO.Directory]::CreateDirectory((Split-Path $to)); Move-Item -LiteralPath $from -Destination $to -Force }
function Kill-Ads { foreach ($a in $Ads) { Remove-Item -LiteralPath (Join-Path $box $a) -Force } }
$calc = "$env:SystemRoot\System32\calc.exe"
$right = @('B', 'A', 'C', 'B', 'C', 'A')

# The model student: everything right, standard names.
function Perfect([string]$skip = '') {
  $g = Mk (Join-Path $desk 'Gazetka')
  if ($skip -notmatch 'logo') { Img (Join-Path $g 'logo.png') }
  if ($skip -notmatch 'ogl') { Txt (Join-Path $g 'ogłoszenie.txt') "Wycieczka do Krakowa 12 grudnia!" }
  if ($skip -notmatch 'koszt') { Txt (Join-Path $g 'koszt.txt') '1538' }
  if ($skip -notmatch 'zdj') {
    $z = Mk (Join-Path $g 'Zdjęcia')
    foreach ($p in $Pictures) { Mv (Join-Path $box $p) (Join-Path $z $p) }
    Rename-Item -LiteralPath (Join-Path $z $Photo) 'choinka.jpg'
  }
  if ($skip -notmatch 'ads') { Kill-Ads }
  if ($skip -notmatch 'lnk') { Lnk (Join-Path $desk 'Kalkulator.lnk') $calc }
  if ($skip -notmatch 'quiz') { Quiz $right }
}

$cases = @(
  @{ n = 'nothing done'; w = 0; q = 0; do = { } },
  @{ n = 'perfect'; w = 8; q = 6; do = { Perfect } },
  @{ n = 'sloppy names'; w = 8; q = 6; note = 'Gazetka'; do = {
      $g = Mk (Join-Path $desk 'gazetka klasowa 5')
      Img (Join-Path $g 'Logo gazetki.PNG') 'pencil'
      Txt (Join-Path $g 'ogloszenie.txt.txt') 'jedziemy do krakowa 12.12'
      Txt (Join-Path $g 'Koszt.txt') '1 538 zł'
      $z = Mk (Join-Path $g 'zdjecia')
      foreach ($p in $Pictures) { Mv (Join-Path $box $p) (Join-Path $z $p) }
      Rename-Item -LiteralPath (Join-Path $z $Photo) 'Choinka.jpg'
      Kill-Ads
      Lnk (Join-Path $g 'kalkulator.lnk') $calc
      Quiz @('b', 'a)', 'C) skrót', '\nb', '(c)', 'A') } },
  @{ n = 'Ukrainian names, Cyrillic answers'; w = 8; q = 6; do = {
      $g = Mk (Join-Path $desk 'Газетка')
      Img (Join-Path $g 'логотип.png')
      Txt (Join-Path $g 'оголошення.txt') 'Їдемо до Кракова 12 грудня'
      Txt (Join-Path $g 'вартість.txt') '1538 злотих' 'bom'
      $z = Mk (Join-Path $g 'Фото')
      foreach ($p in $Pictures) { Mv (Join-Path $box $p) (Join-Path $z $p) }
      Rename-Item -LiteralPath (Join-Path $z $Photo) 'ялинка.jpg'
      Kill-Ads
      Lnk (Join-Path $desk 'Калькулятор.lnk') $calc
      Quiz @('В', 'А', 'С', 'в', 'с', 'а') } },
  @{ n = 'saved in Pictures and Documents'; w = 8; q = 6; note = 'Obrazach'; do = {
      $g = Mk (Join-Path $desk 'Gazetka')
      Img (Join-Path $pics 'Bez tytułu.png')
      Txt (Join-Path $docs 'ogłoszenie.txt') 'Kraków, 12 grudnia' 'ansi'
      Txt (Join-Path $docs 'koszt.txt') '1538' 'utf16'
      $z = Mk (Join-Path $desk 'Zdjęcia')
      foreach ($p in $Pictures) { Mv (Join-Path $box $p) (Join-Path $z $p) }
      Rename-Item -LiteralPath (Join-Path $z $Photo) 'choinka.jpg'
      Kill-Ads
      Lnk (Join-Path $desk 'Kalkulator — skrót.lnk') "$env:SystemRoot\explorer.exe" 'shell:AppsFolder\Microsoft.WindowsCalculator_8wekyb3d8bbwe!App'
      Quiz $right (Join-Path $docs 'quiz.txt') } },
  @{ n = 'pictures copied, not moved'; w = 8; q = 6; note = 'skopiowane'; do = {
      Perfect 'zdj'
      $z = Mk (Join-Path $desk 'Gazetka\Zdjęcia')
      foreach ($p in $Pictures) { Copy-Item -LiteralPath (Join-Path $box $p) -Destination (Join-Path $z $p) }
      Rename-Item -LiteralPath (Join-Path $z $Photo) 'choinka.jpg' } },
  @{ n = 'pictures in "Nowy folder"'; w = 8; q = 6; note = 'Nowy folder'; do = {
      Perfect 'zdj'
      $z = Mk (Join-Path $desk 'Gazetka\Nowy folder')
      foreach ($p in $Pictures) { Mv (Join-Path $box $p) (Join-Path $z $p) }
      Rename-Item -LiteralPath (Join-Path $z $Photo) 'choinka.jpg' } },
  @{ n = 'blank logo, wrong sum, no date, wrong answers'; w = 5; q = 2; do = {
      Perfect 'logo ogl koszt quiz'
      Img (Join-Path $desk 'Gazetka\logo.png') 'blank'
      Txt (Join-Path $desk 'Gazetka\ogłoszenie.txt') 'Jedziemy do Krakowa.'
      Txt (Join-Path $desk 'Gazetka\koszt.txt') '1500'
      Quiz @('C', 'C', 'C', 'C', 'C', 'C') } },
  @{ n = 'answers in one line at the end'; w = 8; q = 6; do = {
      Perfect 'quiz'
      Txt $quiz ([IO.File]::ReadAllText($quiz) + "`r`n1B 2A 3C 4B 5C 6A`r`n") } },
  @{ n = 'answers as words'; w = 8; q = 6; do = {
      Perfect 'quiz'
      Quiz @('Paint', 'Notatnik', 'skrót', 'folder zostaje', 'kot.jpg', 'programy użytkowe') } },
  @{ n = 'WordPad and Word files'; w = 8; q = 6; do = {
      Perfect 'ogl koszt'
      [IO.File]::WriteAllText((Join-Path $desk 'Gazetka\ogłoszenie.rtf'), '{\rtf1\ansi\deff0{\fonttbl{\f0 Calibri;}}\f0\fs22 Wycieczka do Krak\u243?w\par 12 grudnia\par}', [Text.Encoding]::ASCII)
      Docx (Join-Path $desk 'Gazetka\koszt.docx') 'Cała wycieczka: 1538 zł' } },
  @{ n = 'Gazetka inside Skrzynka, choinka without .jpg'; w = 8; q = 6; note = 'bez rozszerzenia'; do = {
      $g = Mk (Join-Path $box 'Gazetka')
      Img (Join-Path $g 'logo.png')
      Txt (Join-Path $g 'ogłoszenie.txt') 'Kraków 12 grudnia'
      Txt (Join-Path $g 'koszt.txt') '1538,00 zł'
      $z = Mk (Join-Path $g 'Zdjęcia')
      foreach ($p in $Pictures) { Mv (Join-Path $box $p) (Join-Path $z $p) }
      Rename-Item -LiteralPath (Join-Path $z $Photo) 'choinka'
      Kill-Ads
      Lnk (Join-Path $desk 'Kalkulator.lnk') $calc
      Quiz $right } },
  @{ n = 'deleted files that had to stay'; w = 8; q = 6; gone = $true; do = {
      Perfect
      Remove-Item -LiteralPath (Join-Path $box 'kolęda.wav') -Force } },
  @{ n = 'half done: folder, ads, shortcut'; w = 3; q = 0; do = {
      [void](Mk (Join-Path $desk 'Gazetka'))
      Kill-Ads
      Lnk (Join-Path $desk 'calc.lnk') $calc } }
)

$ok = 0
$fail = @()
foreach ($t in $cases) {
  try {
    foreach ($x in @((Join-Path $pics 'Bez tytułu.png'), (Join-Path $docs 'ogłoszenie.txt'), (Join-Path $docs 'koszt.txt'), (Join-Path $docs 'quiz.txt'))) {
      Remove-Item -LiteralPath $x -Force -ErrorAction SilentlyContinue
    }
    & $Clean | Out-Null
    & $Prepare | Out-Null
    & $t.do
    $out = ((& $Check) | Out-String).Trim()
  } catch { $out = 'ERROR: ' + $_.Exception.Message }
  $w = -1; $q = -1
  if ($out -match 'wynik:\s*(\d+)/8') { $w = [int]$Matches[1] }
  if ($out -match 'quiz:\s*(\d+)/6') { $q = [int]$Matches[1] }
  $good = $w -eq $t.w -and $q -eq $t.q
  if ($t.note -and $out -notmatch [regex]::Escape($t.note)) { $good = $false }
  if ($t.gone -and $out -notmatch 'zniknęło') { $good = $false }
  if ($good) { $ok++; Write-Output "ok    $($t.n)" }
  else { $fail += $t.n; Write-Output "FAIL  $($t.n): expected $($t.w)/8 quiz $($t.q)/6$(if ($t.note) { ", note '$($t.note)'" })`n      got: $out" }
}
& $Clean | Out-Null
Remove-Item -LiteralPath (Join-Path $pics 'Bez tytułu.png') -Force -ErrorAction SilentlyContinue
Write-Output "test gazetka: $ok/$($cases.Count) ok$(if ($fail.Count) { ' | FAIL: ' + ($fail -join '; ') })"
