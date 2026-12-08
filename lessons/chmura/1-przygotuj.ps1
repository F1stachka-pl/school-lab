# Lekcja „Chmura klasy” (7 klasa, podsumowanie: usługi w chmurze i tłumacze online), krok 1:
# tworzy na pulpicie ucznia folder Materiały - chmura (zdjęcie do wgrania) i plik z zadaniem,
# zapamiętuje czas (Check liczy konta zalogowane z tego komputera od teraz) i otwiera Chmurę
# klasy w przeglądarce. Tłumacz online potrzebuje internetu: włącz go przyciskiem Internet.
#HEAD
#LIB
foreach ($p in @($mat, $task)) { if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force } }
[void][IO.Directory]::CreateDirectory($mat)
Add-Type -AssemblyName System.Drawing
$bmp = New-Object Drawing.Bitmap 800, 520
$g = [Drawing.Graphics]::FromImage($bmp)
$g.SmoothingMode = 'AntiAlias'
$sky = New-Object Drawing.Drawing2D.LinearGradientBrush((New-Object Drawing.Point 0, 0), (New-Object Drawing.Point 0, 360), [Drawing.Color]::FromArgb(110, 170, 235), [Drawing.Color]::FromArgb(220, 235, 250))
$g.FillRectangle($sky, 0, 0, 800, 520)
$g.FillEllipse((New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(255, 215, 60))), 640, 40, 90, 90)
$g.FillPolygon((New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(120, 120, 140))), [Drawing.Point[]]@((New-Object Drawing.Point 0, 380), (New-Object Drawing.Point 230, 140), (New-Object Drawing.Point 460, 380)))
$g.FillPolygon((New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(150, 150, 170))), [Drawing.Point[]]@((New-Object Drawing.Point 300, 380), (New-Object Drawing.Point 540, 110), (New-Object Drawing.Point 800, 380)))
$g.FillPolygon([Drawing.Brushes]::White, [Drawing.Point[]]@((New-Object Drawing.Point 495, 160), (New-Object Drawing.Point 540, 110), (New-Object Drawing.Point 585, 160)))
$g.FillRectangle((New-Object Drawing.SolidBrush ([Drawing.Color]::FromArgb(80, 160, 80))), 0, 370, 800, 150)
$f = New-Object Drawing.Font('Arial', 34, [Drawing.FontStyle]::Bold)
$g.DrawString('Wycieczka klasowa', $f, [Drawing.Brushes]::White, 30, 430)
$g.Dispose()
$bmp.Save((Join-Path $mat $photo), [Drawing.Imaging.ImageFormat]::Jpeg)
$bmp.Dispose()

$utf8 = New-Object Text.UTF8Encoding $true
$text = @"
CHMURA KLASY

Adres: $cloud

1. Zaloguj się do Chmury klasy (imię i nazwisko).
2. Utwórz folder Projekt.
3. Wgraj do folderu Projekt zdjęcie z folderu Materiały - chmura.
4. W folderze Projekt utwórz dokument Tłumaczenia.
5. Otwórz dokument Teksty do tłumaczenia (Udostępnione dla mnie).
   Przetłumacz teksty 1, 2 i 3 tłumaczem online. Wklej tłumaczenia do dokumentu Tłumaczenia.
6. Udostępnij dokument Tłumaczenia koledze lub koleżance.
7. W dokumencie Ankieta klasy dodaj komentarz: Twój ulubiony przedmiot.
8. Ktoś zepsuł Twój dokument Wiersz. Przywróć jego poprzednią wersję.
9. Twoje Wypracowanie jest w koszu. Przywróć je.
10. Pobierz na komputer plik Plakat - dzień otwarty.
11. Rozwiąż Quiz w chmurze.
"@
[IO.File]::WriteAllText($task, $text.Replace("`r`n", "`n").Replace("`n", "`r`n"), $utf8)
[void][IO.Directory]::CreateDirectory((Split-Path $state))
@{ t = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds(); photo = (Sha (Join-Path $mat $photo)) } | ConvertTo-Json | Set-Content -LiteralPath $state -Encoding UTF8
& 'C:\ProgramData\labctl\labctl.cmd' open-url ([Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($cloud + '/')))
Write-Output "gotowe: Materiały - chmura, zadanie na pulpicie, Chmura klasy otwarta ($cloud)"
