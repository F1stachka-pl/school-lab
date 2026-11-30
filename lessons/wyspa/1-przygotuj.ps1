# Lekcja „Wyspa skarbów” (5 klasa, praktyczna: operacje na folderach, plikach i skrótach), krok 1:
# tworzy na pulpicie ucznia folder Wyspa skarbów (mapa, 5 monet z literami hasła, zdjęcie do zmiany
# nazwy, 3 pułapki, pliki, których nie wolno usunąć) i plik z zadaniem. Poprzednią wyspę zastępuje.
#HEAD
foreach ($p in $isl, (Join-Path $desk 'Mój skarbiec')) {
  if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force }
}
foreach ($d in 'Plaża', 'Las\Stara dębina\Dziupla', 'Las\Polana', 'Jaskinia\Ciemny korytarz\Skrzynia', 'Jaskinia\Jezioro', 'Wodospad', 'Port') {
  [void][IO.Directory]::CreateDirectory((Join-Path $isl $d))
}
$utf8 = New-Object Text.UTF8Encoding $true
function New-Text([string]$path, [string]$text) { [IO.File]::WriteAllText($path, $text.Replace("`r`n", "`n").Replace("`n", "`r`n"), $utf8) }

Add-Type -AssemblyName System.Drawing
function New-Picture([string]$path, [string]$text, [string]$bg) {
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
  $bmp.Save($path, [Drawing.Imaging.ImageFormat]::Jpeg)
  $bmp.Dispose()
}

New-Picture (Join-Path $Hollow 'mapa.jpg') "MAPA`nSKARBU" '#A0522D'
New-Picture (Join-Path $Falls $Photo) "PAPUGA" '#27AE60'
New-Picture (Join-Path $isl $Decoys[0]) 'MUSZELKA' '#E59866'
New-Picture (Join-Path $isl $Decoys[1]) 'LIŚĆ' '#1E8449'
New-Picture (Join-Path $isl $Decoys[2]) 'STATEK' '#2471A3'
for ($i = 0; $i -lt $Coins.Count; $i++) {
  New-Text (Join-Path $Chest $Coins[$i]) "Złota moneta nr $($i + 1)`n`nLitera hasła: $($Word[$i])`n"
}
foreach ($t in $Traps) { New-Text (Join-Path $isl "$t\pułapka.txt") "BUUUM! To pułapka.`nUsuń ten plik.`n" }
New-Text (Join-Path $isl 'Plaża\list w butelce.txt') "Ahoj, piracie!`n`nSkarb kapitana jest ukryty na tej wyspie.`nZadania znajdziesz na pulpicie: ZADANIE - wyspa skarbów.txt`n`nKapitan Hak`n"
New-Text (Join-Path $isl 'Jaskinia\Jezioro\nic tu nie ma.txt') "Nic tu nie ma. Szukaj dalej!`n"
New-Text (Join-Path $isl 'Las\Polana\notatka.txt') "Mapa? Szukaj w starym dębie.`n"

New-Text $task @"
WYSPA SKARBÓW

1. Na pulpicie utwórz folder: Mój skarbiec
2. Mapę (Las, Stara dębina, Dziupla) SKOPIUJ do folderu Mój skarbiec.
3. W folderze Mój skarbiec utwórz folder Monety.
   PRZENIEŚ do niego 5 monet (Jaskinia, Ciemny korytarz, Skrzynia).
4. Na monetach są litery. Ułóż hasło.
   W folderze Mój skarbiec utwórz plik tekstowy hasło i wpisz hasło.
5. Zdjęcie IMG_2047 (folder Wodospad): zmień nazwę na to, co na nim widać.
6. Usuń 3 pliki „pułapka”. Nic innego nie usuwaj!
7. Na pulpicie utwórz skrót do folderu Skrzynia.
8. Na pulpicie utwórz skrót do programu Paint.
"@
$n = (Files $isl).Count
Write-Output "gotowe: Wyspa skarbów ($n plików), zadanie na pulpicie"
