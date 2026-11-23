# Lekcja „Wielkie porządki”, krok 1: tworzy na pulpicie ucznia folder Bałagan (zdjęcia, dźwięki,
# dokumenty i 3 kopie, wszystko wymieszane), kładzie ważne.txt do Kosza ucznia, a na pulpit
# plik z zadaniem. Poprzedni Bałagan zastępuje.
#HEAD
if (Test-Path -LiteralPath $dir) { Remove-Item -LiteralPath $dir -Recurse -Force }
[void][IO.Directory]::CreateDirectory($dir)
$utf8 = New-Object Text.UTF8Encoding $true

Add-Type -AssemblyName System.Drawing
function New-Picture([string]$name, [string]$text, [string]$bg) {
  $bmp = New-Object Drawing.Bitmap 640, 480
  $g = [Drawing.Graphics]::FromImage($bmp)
  try {
    $g.Clear([Drawing.ColorTranslator]::FromHtml($bg))
    $g.TextRenderingHint = [Drawing.Text.TextRenderingHint]::AntiAlias
    $font = New-Object Drawing.Font 'Segoe UI', 48, ([Drawing.FontStyle]::Bold)
    $fmt = New-Object Drawing.StringFormat
    $fmt.Alignment = [Drawing.StringAlignment]::Center; $fmt.LineAlignment = [Drawing.StringAlignment]::Center
    $g.DrawString($text, $font, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF 20, 0, 600, 480), $fmt)
    $font.Dispose()
  } finally { $g.Dispose() }
  $type = if ($name -like '*.png') { [Drawing.Imaging.ImageFormat]::Png } else { [Drawing.Imaging.ImageFormat]::Jpeg }
  $bmp.Save((Join-Path $dir $name), $type)
  $bmp.Dispose()
}

# Melodia z prostych tonów (0 = cisza), WAV 8-bit mono: otwiera się w każdym odtwarzaczu.
function New-Sound([string]$name, [int[]]$notes) {
  $rate = 11025; $len = [int]($rate * 0.3)
  $data = New-Object byte[] ($notes.Count * $len)
  for ($k = 0; $k -lt $notes.Count; $k++) {
    $f = $notes[$k]
    for ($i = 0; $i -lt $len; $i++) {
      $v = 128
      if ($f) { $v = 128 + [int](80 * [Math]::Min(1.0, ($len - $i) / 300.0) * [Math]::Sin(2 * [Math]::PI * $f * $i / $rate)) }
      $data[$k * $len + $i] = [byte]$v
    }
  }
  $ms = New-Object IO.MemoryStream
  $w = New-Object IO.BinaryWriter $ms
  $a = [Text.Encoding]::ASCII
  $w.Write($a.GetBytes('RIFF')); $w.Write([int](36 + $data.Length)); $w.Write($a.GetBytes('WAVEfmt '))
  $w.Write([int]16); $w.Write([int16]1); $w.Write([int16]1); $w.Write([int]$rate); $w.Write([int]$rate)
  $w.Write([int16]1); $w.Write([int16]8); $w.Write($a.GetBytes('data')); $w.Write([int]$data.Length); $w.Write($data)
  $w.Flush()
  [IO.File]::WriteAllBytes((Join-Path $dir $name), $ms.ToArray())
}

# RTF (otwiera WordPad i Word); polskie litery jako \uN.
function New-Rtf([string]$name, [string]$text) {
  $sb = New-Object Text.StringBuilder '{\rtf1\ansi\deff0{\fonttbl{\f0 Calibri;}}\f0\fs28 '
  foreach ($ch in $text.ToCharArray()) {
    if ($ch -eq "`n") { [void]$sb.Append('\par ') }
    elseif ($ch -eq "`r") { }
    elseif ([int]$ch -gt 127) { [void]$sb.Append('\u' + [int]$ch + '?') }
    elseif ('\{}'.IndexOf($ch) -ge 0) { [void]$sb.Append('\' + $ch) }
    else { [void]$sb.Append($ch) }
  }
  [void]$sb.Append('}')
  [IO.File]::WriteAllText((Join-Path $dir $name), $sb.ToString(), [Text.Encoding]::ASCII)
}
function New-Text([string]$name, [string]$text) { [IO.File]::WriteAllText((Join-Path $dir $name), $text, $utf8) }

New-Picture 'kot.jpg' 'KOT' '#E67E22'
New-Picture 'pies.png' 'PIES' '#8E5A2B'
New-Picture 'zachód słońca.jpg' "ZACHÓD`nSŁOŃCA" '#C0392B'
New-Picture $Rename "WYCIECZKA`nNAD MORZE" '#2980B9'
New-Sound 'dzwonek.wav' @(880, 0, 880, 0, 880, 0, 880)
New-Sound 'melodia.wav' @(262, 294, 330, 349, 392, 392, 0, 440, 440, 392)
New-Sound 'piosenka.wav' @(392, 330, 330, 349, 294, 294, 262, 330, 392)   # „Wlazł kotek na płotek”
New-Rtf 'wypracowanie.rtf' "Moje wakacje`n`nW wakacje pojechałem z rodziną nad morze. Codziennie kąpaliśmy się i budowaliśmy zamki z piasku."
New-Text 'plan lekcji.txt' "PLAN LEKCJI 5A`r`n`r`nPoniedziałek: polski, matematyka, informatyka, WF`r`nWtorek: angielski, przyroda, historia, muzyka`r`nŚroda: matematyka, polski, plastyka, WF`r`n"
New-Text 'lista zakupów.txt' "Lista zakupów:`r`n- mleko`r`n- chleb`r`n- jabłka`r`n- zeszyt w kratkę`r`n"
New-Text 'przepis na naleśniki.txt' "Naleśniki`r`n`r`n1 szklanka mąki, 1 szklanka mleka, 2 jajka, szczypta soli.`r`nWymieszaj i smaż na patelni z obu stron.`r`n"
Copy-Item -LiteralPath (Join-Path $dir 'kot.jpg') -Destination (Join-Path $dir $Copies[0])
Copy-Item -LiteralPath (Join-Path $dir 'piosenka.wav') -Destination (Join-Path $dir $Copies[1])
Copy-Item -LiteralPath (Join-Path $dir 'plan lekcji.txt') -Destination (Join-Path $dir $Copies[2])
$count = @(Get-ChildItem -LiteralPath $dir -File).Count

$text = @"
WIELKIE PORZĄDKI

Na pulpicie jest folder Bałagan. Zrób w nim porządek:

1. W folderze Bałagan utwórz trzy foldery: Zdjęcia, Muzyka, Dokumenty.
2. Przenieś każdy plik do właściwego folderu.
3. Usuń kopie: pliki, które mają w nazwie słowo „kopia”.
4. Zmień nazwę zdjęcia IMG_0041 na: wycieczka
5. Ktoś przez pomyłkę usunął plik ważne.txt. Przywróć go z Kosza i przenieś do folderu Dokumenty.
6. W folderze Bałagan mają zostać tylko trzy foldery, bez luźnych plików.

Podpowiedzi:
Ctrl+X  wytnij       Ctrl+C  kopiuj      Ctrl+V  wklej
F2      zmień nazwę  Delete  usuń        Ctrl+Z  cofnij
"@
[IO.File]::WriteAllText($task, $text.Replace("`r`n", "`n").Replace("`n", "`r`n"), $utf8)

# ważne.txt w Koszu ucznia: para $I (skąd usunięto, kiedy, rozmiar) + $R (treść), jak robi to Windows.
$msg = "gotowe: Bałagan ($count plików), zadanie na pulpicie"
try {
  if (-not (Test-Path -LiteralPath $bin)) {
    [void][IO.Directory]::CreateDirectory($bin)
    & icacls.exe $bin /inheritance:r /grant:r '*S-1-5-18:(OI)(CI)F' '*S-1-5-32-544:(OI)(CI)F' "*$($sid):(OI)(CI)F" | Out-Null
    & icacls.exe $bin /setowner $st | Out-Null
  }
  $body = [byte[]]($utf8.GetPreamble() + $utf8.GetBytes("To jest bardzo ważny plik. Dobrze, że udało się go uratować!`r`n"))
  $orig = Join-Path $dir $Binned
  [IO.File]::WriteAllBytes((Join-Path $bin '$RLABPRZ.txt'), $body)
  $ms = New-Object IO.MemoryStream
  $w = New-Object IO.BinaryWriter $ms
  $w.Write([long]2); $w.Write([long]$body.Length); $w.Write([long]((Get-Date).AddMinutes(-10).ToFileTime()))
  $w.Write([int]($orig.Length + 1)); $w.Write([Text.Encoding]::Unicode.GetBytes($orig + [char]0))
  $w.Flush()
  [IO.File]::WriteAllBytes((Join-Path $bin '$ILABPRZ.txt'), $ms.ToArray())
  $msg += ", $Binned w Koszu"
} catch { $msg += ". uwaga: nie udało się włożyć $Binned do Kosza ($($_.Exception.Message)), zadanie 5 nie zadziała" }
Write-Output $msg
