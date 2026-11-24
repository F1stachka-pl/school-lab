# Lekcja „Archiwa i kompresja”, krok 1: tworzy na pulpicie ucznia folder Archiwa (wycieczka.zip do
# rozpakowania, folder Projekt do spakowania, folder Kompresja z trzema plikami do porównania,
# matrioszka.zip: ZIP w ZIP-ie w ZIP-ie, ostatni z hasłem zip3) i plik z zadaniem. Poprzedni zastępuje.
#HEAD
foreach ($p in $dir, $task) { if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force } }
$utf8 = New-Object Text.UTF8Encoding $true
function Save-Text([string]$path, [string]$text) { [IO.File]::WriteAllText($path, ($text -replace "`r?`n", "`r`n"), $utf8) }
foreach ($d in 'Projekt', 'Kompresja') { [void][IO.Directory]::CreateDirectory((Join-Path $dir $d)) }

# Matrioszka: zbudowana na Macu (zip -P zip3), bo .NET nie umie ZIP z hasłem.
[IO.File]::WriteAllBytes((Join-Path $dir 'matrioszka.zip'), [Convert]::FromBase64String('UEsDBAoAAAAAAHWjeF1yB11FxAEAAMQBAAAMAAAAd2Fyc3R3YTIuemlwUEsDBAoAAAAAAHWjeF03SEwpSgEAAEoBAAAMAAAAd2Fyc3R3YTMuemlwUEsDBAoAAAAAAHWjeF31UVvi2AAAANgAAAAIAAAAc2VqZi56aXBQSwMECgAJAAAAdaN4XVvy+bdYAAAATAAAAAcAAABrb2QudHh0DyCv02+CxA+u9RBuVA7gpKajrtpecxwGuOnBdbtECzCH/Z/gXD3Ptav1x6CwUfPRC9sg0VU/3gk/R7omVai9z9A11MKljFZhqSwt3FFMvZmQ9tIcn+/u61BLBwhb8vm3WAAAAEwAAABQSwECHgMKAAkAAAB1o3hdW/L5t1gAAABMAAAABwAAAAAAAAABAAAApIEAAAAAa29kLnR4dFBLBQYAAAAAAQABADUAAACNAAAAAABQSwECHgMKAAAAAAB1o3hd9VFb4tgAAADYAAAACAAAAAAAAAAAAAAApIEAAAAAc2VqZi56aXBQSwUGAAAAAAEAAQA2AAAA/gAAAAAAUEsBAh4DCgAAAAAAdaN4XTdITClKAQAASgEAAAwAAAAAAAAAAAAAAKSBAAAAAHdhcnN0d2EzLnppcFBLBQYAAAAAAQABADoAAAB0AQAAAABQSwECHgMKAAAAAAB1o3hdcgddRcQBAADEAQAADAAAAAAAAAAAAAAApIEAAAAAd2Fyc3R3YTIuemlwUEsFBgAAAAABAAEAOgAAAO4BAAAAAA=='))

$fs = [IO.File]::Open((Join-Path $dir 'wycieczka.zip'), 'Create')
try {
  $z = New-Object IO.Compression.ZipArchive $fs, ([IO.Compression.ZipArchiveMode]::Create)
  try {
    $body = @("Wycieczka do Krakowa`r`n8:00 zbiórka pod szkołą`r`n10:30 Wawel`r`n13:00 obiad`r`n15:00 Sukiennice`r`n19:00 powrót",
      "Co zabrać:`r`n- legitymację szkolną`r`n- drugie śniadanie`r`n- wodę`r`n- kurtkę przeciwdeszczową",
      "Regulamin wycieczki:`r`n1. Słuchamy opiekunów.`r`n2. Nie oddalamy się od grupy.`r`n3. Telefon zawsze naładowany.")
    for ($i = 0; $i -lt 3; $i++) {
      $s = $z.CreateEntry($Trip[$i]).Open(); $b = $utf8.GetPreamble() + $utf8.GetBytes($body[$i]); $s.Write($b, 0, $b.Length); $s.Dispose()
    }
  } finally { $z.Dispose() }
} finally { $fs.Dispose() }

Save-Text (Join-Path $dir "Projekt\$($Proj[0])") "Referat: Historia komputerów`n`nPierwsze komputery zajmowały całe pokoje..."
Save-Text (Join-Path $dir "Projekt\$($Proj[1])") "Bibliografia:`n1. Encyklopedia PWN`n2. Podręcznik do informatyki, klasa 8"
Save-Text (Join-Path $dir "Projekt\$($Proj[2])") "Notatki: dodać zdjęcie ENIAC-a, sprawdzić daty."

# Kompresja: tekst z powtórzeniami (zmniejszy się bardzo), JPG (już skompresowany, prawie nic), BMP (bez kompresji, sporo).
$k = Join-Path $dir 'Kompresja'
Save-Text (Join-Path $k $Comp[0]) (("Litwo! Ojczyzno moja! ty jesteś jak zdrowie. Ile cię trzeba cenić, ten tylko się dowie, kto cię stracił.`n") * 3000)
Add-Type -AssemblyName System.Drawing
$bmp = New-Object Drawing.Bitmap 320, 240
$g = [Drawing.Graphics]::FromImage($bmp)
$rnd = New-Object Random 8
$g.Clear([Drawing.Color]::White)
for ($i = 0; $i -lt 150; $i++) {
  $br = New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb($rnd.Next(256), $rnd.Next(256), $rnd.Next(256)))
  $g.FillEllipse($br, $rnd.Next(-10, 320), $rnd.Next(-10, 240), $rnd.Next(5, 45), $rnd.Next(5, 45)); $br.Dispose()
}
$g.Dispose()
$bmp.Save((Join-Path $k $Comp[1]), [Drawing.Imaging.ImageFormat]::Jpeg)
$bmp.Save((Join-Path $k $Comp[2]), [Drawing.Imaging.ImageFormat]::Bmp)
$bmp.Dispose()

Save-Text $task @'
ARCHIWA I KOMPRESJA

Pliki do zadań są w folderze Archiwa na pulpicie.
Rozpakować: prawy przycisk na archiwum, „Wyodrębnij wszystkie”.
Spakować: prawy przycisk na pliku lub folderze, „Wyślij do”, „Folder skompresowany (zip)”.

CZĘŚĆ 1. ZADANIA

1. Rozpakuj archiwum wycieczka.zip.
2. Spakuj folder Projekt do archiwum ZIP.
3. W folderze Kompresja są trzy pliki. Spakuj każdy osobno do ZIP i porównaj
   rozmiar przed i po spakowaniu (kolumna Rozmiar). Odpowiedz na pytania 2 i 3.
4. matrioszka.zip to archiwum w archiwum w archiwum. Ostatnie, sejf.zip,
   ma hasło. Hasło to rozszerzenie archiwów wbudowanych w Windows (3 małe litery)
   i od razu po nim liczba plików w folderze Projekt. W sejfie jest kod.

CZĘŚĆ 2. ODPOWIEDZI
Wpisz odpowiedź po znaku = i zapisz ten plik (Ctrl+S).

1. Kod z sejfu: =
2. Który plik zmniejszył się najbardziej? A tekst.txt  B zdjęcie.jpg  C obraz.bmp =
3. Który prawie się nie zmniejszył? A tekst.txt  B zdjęcie.jpg  C obraz.bmp =

Dopasuj format do opisu. Wpisz literę.
A .zip   B .rar   C .7z   D .tar.gz   E .iso

4. Wbudowany w Windows: otworzysz go bez dodatkowych programów. =
5. Format darmowego programu 7-Zip, zwykle kompresuje najmocniej. =
6. Obraz płyty CD lub DVD. =
7. Popularny w Linuksie: tar łączy pliki w jeden, gzip go kompresuje. =
8. Format płatnego programu WinRAR. =

TAK czy NIE?

9. Spakowanie pliku tekstowego może zmniejszyć go kilka razy. =
10. Spakowanie zdjęcia JPG zmniejszy je mniej więcej o połowę. =
11. Po rozpakowaniu pliki są gorszej jakości niż przed spakowaniem. =
12. Plik .docx z Worda to w środku archiwum ZIP. =
'@
Write-Output 'gotowe: folder Archiwa, zadanie na pulpicie'
