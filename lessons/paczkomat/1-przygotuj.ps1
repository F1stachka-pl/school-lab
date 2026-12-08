# Lekcja „Paczkomat” (8 klasa, PR nr 2 „Operacje z archiwami”), krok 1: tworzy na pulpicie ucznia
# folder Paczkomat i plik z zadaniem. W folderze: magazyn.zip (60 paczek w folderach miast), zwrot.zip
# + etykieta.txt, od nieznajomego.zip z fałszywym .exe, folder Dla babci (3 duże zdjęcia z szumem,
# kompresja nic nie da), Dane klienta, Przepis, skrytka-17.7z (hasło i ukryte nazwy) + SMS.txt,
# archiwum klienta.zip z jednym uszkodzonym plikiem. Potrzebny 7-Zip. Poprzedni folder zastępuje.
#HEAD
if ($No7z) { Write-Output $No7z; return }
foreach ($p in $dir, $task) { if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force } }
$utf8 = New-Object Text.UTF8Encoding $true
function Save-Text([string]$path, [string]$text) { [IO.File]::WriteAllText($path, ($text -replace "`r?`n", "`r`n"), $utf8) }
function New-Dir([string]$name) { $p = Join-Path $dir $name; [void][IO.Directory]::CreateDirectory($p); $p }
# ZIP z listy @{ 'ścieżka w archiwum' = 'treść' }; $store: te pliki bez kompresji.
function Make-Zip([string]$path, $items, $store = @()) {
  $fs = [IO.File]::Open($path, 'Create')
  try {
    $z = New-Object IO.Compression.ZipArchive $fs, ([IO.Compression.ZipArchiveMode]::Create)
    try {
      foreach ($k in $items.Keys) {
        $lvl = if ($store -contains $k) { 'NoCompression' } else { 'Optimal' }
        $s = $z.CreateEntry($k, [IO.Compression.CompressionLevel]$lvl).Open()
        $b = $utf8.GetPreamble() + $utf8.GetBytes(($items[$k] -replace "`r?`n", "`r`n")); $s.Write($b, 0, $b.Length); $s.Dispose()
      }
    } finally { $z.Dispose() }
  } finally { $fs.Dispose() }
}
[void][IO.Directory]::CreateDirectory($dir)

# 1. Magazyn: 60 paczek w folderach miast. Paczka 158 jest dużo większa od innych.
$names = 'Anna Nowak', 'Jan Kowalski', 'Ola Wiśniewska', 'Piotr Wójcik', 'Kasia Lewandowska', 'Tomek Zieliński',
  'Ewa Szymańska', 'Marek Dąbrowski', 'Zosia Kozłowska', 'Bartek Jankowski'
$things = 'książka', 'słuchawki', 'buty', 'gra planszowa', 'kubek', 'bluza', 'klocki', 'ładowarka', 'plecak', 'piłka'
$mag = [ordered]@{}
for ($n = 101; $n -le 160; $n++) {
  $i = $n - 101
  $body = "Paczka nr $n`nOdbiorca: $($names[$i % 10]), $($City[[string]$Map[$i]])`nZawartość: $($things[($i * 3) % 10])"
  if ($n -eq 137) { $body = "Paczka nr 137`nOdbiorca: Jan Kowalski, Gdańsk`nZawartość: deskorolka" }
  if ($n -eq 158) { $body += "`n`nInstrukcja obsługi:`n" + ((1..400 | ForEach-Object { "Krok ${_}: sprawdź, czy wszystko działa ($(($_ * 7919) % 100000))." }) -join "`n") }
  $mag["$($City[[string]$Map[$i]])/paczka-$n.txt"] = $body
}
Make-Zip (Join-Path $dir 'magazyn.zip') $mag

# 2. Zwrot: do archiwum brakuje etykiety.
Make-Zip (Join-Path $dir 'zwrot.zip') ([ordered]@{
    'formularz zwrotu.txt' = "Zwrot towaru`nPowód: zły rozmiar`nNumer zamówienia: 4471"
    'paragon.txt'          = "Sklep Sportowy`nbuty biegowe, rozmiar 38`n249,99 zł" })
Save-Text (Join-Path $dir 'etykieta.txt') "ETYKIETA ZWROTU`nNadawca: Ola Wiśniewska, Kraków`nOdbiorca: Sklep Sportowy, Poznań`nNumer: ZW-4471"

# 3. Od nieznajomego: list, zdjęcie i „program” (to tekst, nic nie robi).
Make-Zip (Join-Path $dir 'od nieznajomego.zip') ([ordered]@{
    'list.txt'                = "Cześć! Wygrałeś darmowe doładowanie 100 zł!`nUruchom program z archiwum, żeby je odebrać."
    'zdjecie.jpg'             = 'To nie jest prawdziwe zdjęcie.'
    'DARMOWE_DOLADOWANIE.exe' = 'To nie jest prawdziwy program. Gdyby był, mógłby być wirusem.' })

# 4. Dla babci: 3 zdjęcia, każde ponad 1 MB. Losowy szum: ZIP ich nie zmniejszy, trzeba dzielić na części.
Add-Type -AssemblyName System.Drawing
$gran = New-Dir 'Dla babci'
$rnd = New-Object Random 8
$q = New-Object Drawing.Imaging.EncoderParameters 1
$q.Param[0] = New-Object Drawing.Imaging.EncoderParameter ([Drawing.Imaging.Encoder]::Quality), 90L
$jpg = [Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' }
foreach ($f in $Photos) {
  $bmp = New-Object Drawing.Bitmap 1500, 1100, ([Drawing.Imaging.PixelFormat]::Format24bppRgb)
  $bd = $bmp.LockBits((New-Object Drawing.Rectangle 0, 0, 1500, 1100), 'WriteOnly', $bmp.PixelFormat)
  $px = New-Object byte[] ($bd.Stride * 1100); $rnd.NextBytes($px)
  [Runtime.InteropServices.Marshal]::Copy($px, 0, $bd.Scan0, $px.Length); $bmp.UnlockBits($bd)
  $g = [Drawing.Graphics]::FromImage($bmp)
  for ($i = 0; $i -lt 25; $i++) {
    $br = New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(120, $rnd.Next(256), $rnd.Next(256), $rnd.Next(256)))
    $g.FillEllipse($br, $rnd.Next(-100, 1500), $rnd.Next(-100, 1100), $rnd.Next(80, 400), $rnd.Next(80, 400)); $br.Dispose()
  }
  $g.Dispose(); $bmp.Save((Join-Path $gran $f), $jpg, $q); $bmp.Dispose()
}

# 5. Dane klienta (do spakowania z hasłem).
$cli = New-Dir 'Dane klienta'
Save-Text (Join-Path $cli 'umowa.txt') "Umowa najmu skrytki nr 17`nKlient: Anna Nowak`nOkres: 12 miesięcy"
Save-Text (Join-Path $cli 'dane.txt') "Anna Nowak`nul. Kwiatowa 5, 30-001 Kraków`ntel. 600 000 000"

# 6. Przepis (archiwum, które rozpakuje się samo).
Save-Text (Join-Path (New-Dir 'Przepis') 'przepis.txt') "Sernik babci`n1 kg twarogu, 5 jajek, 1 szklanka cukru, 100 g masła.`nPiec 60 minut w 170 stopniach."

# 7. Skrytka 17: 7z z hasłem i ukrytymi nazwami. Kod w SMS-ie.
$tmp = Join-Path $env:TEMP ('paczkomat-' + [guid]::NewGuid())
[void][IO.Directory]::CreateDirectory($tmp)
try {
  Save-Text (Join-Path $tmp 'nagroda.txt') "Paczka odebrana!`nW środku jest: KOMETA"
  & $7z a -t7z -mhe=on "-p$Code" -bso0 -bsp0 -- (Join-Path $dir 'skrytka-17.7z') (Join-Path $tmp 'nagroda.txt') | Out-Null
  if ($LASTEXITCODE) { throw "7-Zip: błąd $LASTEXITCODE przy skrytka-17.7z" }
} finally { Remove-Item -LiteralPath $tmp -Recurse -Force }
Save-Text (Join-Path $dir 'SMS.txt') "Twoja paczka czeka w skrytce nr 17.`nKod odbioru: $Code"

# 8. Archiwum klienta: cennik bez kompresji, potem jedna zmieniona cyfra: zły CRC.
$arch = Join-Path $dir 'archiwum klienta.zip'
Make-Zip $arch ([ordered]@{
    'regulamin.txt'    = "Regulamin skrytek`n1. Paczkę odbierz w ciągu 48 godzin.`n2. Kod odbioru nie udostępniaj nikomu."
    'cennik.txt'       = "Cennik`nGabaryt A: 13,99 zł`nGabaryt B: 15,49 zł`nGabaryt C: 17,99 zł"
    'mapa skrytek.txt' = "Skrytki 1-20: lewa ściana`nSkrytki 21-40: prawa ściana"
    'kontakt.txt'      = "Infolinia: 22 000 00 00`nCzynne 8:00-20:00" }) @('cennik.txt')
$b = [IO.File]::ReadAllBytes($arch)
$at = ([Text.Encoding]::GetEncoding(28591).GetString($b)).IndexOf('17,99')
$b[$at] = [byte][char]'7'
[IO.File]::WriteAllBytes($arch, $b)

Save-Text $task @'
PACZKOMAT

Pracujesz w paczkomacie. Wszystko jest w folderze Paczkomat na pulpicie.
To, co zrobisz, zostaw w folderze Paczkomat.

CZĘŚĆ 1. ZADANIA

1. Klient czeka na paczkę nr 137. Wyjmij z magazyn.zip tylko tę jedną paczkę.
2. Dodaj plik etykieta.txt do archiwum zwrot.zip.
3. Usuń plik .exe z archiwum od nieznajomego.zip. Reszta plików ma zostać w archiwum.
4. Babcia chce zdjęcia z folderu Dla babci. Jej poczta przyjmuje pliki do 1 MB.
   Spakuj folder Dla babci w części, każda najwyżej 1 MB.
5. Spakuj folder Dane klienta z hasłem Kurier2026.
   Bonus: bez hasła nie widać nawet nazw plików.
6. Ciocia nie ma programu do archiwów. Spakuj folder Przepis do pliku .exe,
   który rozpakuje się sam.
7. Odbierz paczkę ze skrytki: skrytka-17.7z.
8. Sprawdź archiwum klienta.zip.

CZĘŚĆ 2. ODPOWIEDZI
Wpisz odpowiedź po znaku = i zapisz ten plik (Ctrl+S).

1. Ile paczek w magazynie jedzie do Wrocławia? =
2. Numer największej paczki w magazynie: =
3. Co jest w skrytce 17? =
4. Który plik w archiwum klienta.zip jest uszkodzony? =
'@
Write-Output 'gotowe: folder Paczkomat, zadanie na pulpicie'
