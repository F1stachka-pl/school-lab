# Lekcja „Gazetka klasowa” (5 klasa, podsumowanie tematu „Programy użytkowe”), krok 1:
# tworzy na pulpicie ucznia folder Skrzynka redakcji (list z danymi o wycieczce, 3 obrazki
# w różnych formatach, 2 reklamy do usunięcia, pliki, których nie wolno usunąć), plik z zadaniem
# i quiz. Poprzednią Skrzynkę, Gazetkę i quiz zastępuje.
#HEAD
#LIB
$old = @(Get-ChildItem -LiteralPath $desk -Directory -Force -ErrorAction SilentlyContinue | Where-Object { Like $_.Name $W.gazetka } | ForEach-Object { $_.FullName })
foreach ($p in @($box, $quiz) + $old) {
  if ($p -and (Test-Path -LiteralPath $p)) { Remove-Item -LiteralPath $p -Recurse -Force }
}
[void][IO.Directory]::CreateDirectory($box)
$utf8 = New-Object Text.UTF8Encoding $true
function New-Text([string]$path, [string]$text) { [IO.File]::WriteAllText($path, $text.Replace("`r`n", "`n").Replace("`n", "`r`n"), $utf8) }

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
  $type = switch ([IO.Path]::GetExtension($name)) { '.png' { [Drawing.Imaging.ImageFormat]::Png } '.bmp' { [Drawing.Imaging.ImageFormat]::Bmp } default { [Drawing.Imaging.ImageFormat]::Jpeg } }
  $bmp.Save((Join-Path $box $name), $type)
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
  [IO.File]::WriteAllBytes((Join-Path $box $name), $ms.ToArray())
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
  [IO.File]::WriteAllText((Join-Path $box $name), $sb.ToString(), [Text.Encoding]::ASCII)
}

New-Text (Join-Path $box $Letter) @"
Drodzy redaktorzy!

12 grudnia nasza klasa jedzie na wycieczkę do Krakowa.
Jedzie 24 uczniów.
Bilet dla jednego ucznia kosztuje 37 zł.
Autobus kosztuje 650 zł.

Wychowawczyni
"@
New-Picture $Pictures[0] 'CHOINKA' '#1E8449'
New-Picture $Pictures[1] "NASZA`nKLASA" '#2471A3'
New-Picture $Pictures[2] 'BAŁWAN' '#5DADE2'
New-Sound 'kolęda.wav' @(392, 440, 392, 330, 0, 392, 440, 392, 330)   # „Cicha noc”
New-Rtf 'wywiad.rtf' "Wywiad z panią woźną`n`n- Od ilu lat pracuje Pani w naszej szkole?`n- Od dwudziestu lat. Znam tu każdy korytarz."
New-Text (Join-Path $box $Ads[0]) "SUPER GRA!!! Kliknij i odbierz 1000 darmowych monet!`n"
New-Text (Join-Path $box $Ads[1]) "GRATULACJE! Wygrałeś telefon! Wyślij SMS, aby go odebrać.`n"

New-Text $task @"
GAZETKA KLASOWA

1. Na pulpicie utwórz folder Gazetka.
2. W programie Paint narysuj logo gazetki.
   Zapisz je w folderze Gazetka jako logo.
3. Przeczytaj list od wychowawczyni (Skrzynka redakcji).
   W Notatniku napisz ogłoszenie: dokąd i kiedy jedzie klasa.
   Zapisz je w folderze Gazetka jako ogłoszenie.
4. Policz Kalkulatorem, ile kosztuje cała wycieczka.
   Wynik wpisz do pliku koszt w folderze Gazetka.
5. W folderze Gazetka utwórz folder Zdjęcia.
   Przenieś do niego wszystkie obrazki ze Skrzynki redakcji.
6. Zdjęcie IMG_0815: zmień nazwę na to, co na nim widać.
7. Usuń 2 reklamy ze Skrzynki redakcji. Nic innego nie usuwaj!
8. Na pulpicie utwórz skrót do Kalkulatora.
9. Odpowiedz na pytania w pliku quiz na pulpicie.
"@
New-Text $quiz @"
QUIZ
Wpisz literę po słowie Odpowiedź. Zapisz plik.

1. Którym programem narysujesz obrazek?
   A) Kalkulator     B) Paint     C) Notatnik
   Odpowiedź:

2. W jakim programie otworzysz plik ogłoszenie.txt?
   A) Notatnik     B) Paint     C) Kalkulator
   Odpowiedź:

3. Ikona ze strzałką w rogu to:
   A) plik     B) folder     C) skrót
   Odpowiedź:

4. Usuwasz skrót do folderu. Co dzieje się z folderem?
   A) folder też znika     B) folder zostaje     C) folder idzie do Kosza
   Odpowiedź:

5. Który plik to obrazek?
   A) piosenka.wav     B) plan.txt     C) kot.jpg
   Odpowiedź:

6. Paint, Notatnik i Kalkulator to:
   A) programy użytkowe     B) systemy operacyjne     C) foldery
   Odpowiedź:
"@
# Odciski plików: Check rozpozna obrazki i reklamy także po zmianie nazwy albo rozszerzenia.
[void][IO.Directory]::CreateDirectory((Split-Path $state))
$pics = @{}; foreach ($p in $Pictures) { $pics[(Sha (Join-Path $box $p))] = $p }
$dec = @{}; foreach ($p in $Decoys) { $dec[(Sha (Join-Path $box $p))] = $p }
@{ t = (Get-Date).ToUniversalTime().ToString('o'); pics = $pics; ads = @($Ads | ForEach-Object { Sha (Join-Path $box $_) }); decoys = $dec } |
  ConvertTo-Json -Depth 4 | Set-Content -LiteralPath $state -Encoding UTF8
$n = (Files $box).Count
Write-Output "gotowe: Skrzynka redakcji ($n plików), zadanie i quiz na pulpicie"
