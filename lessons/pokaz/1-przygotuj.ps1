# Lekcja „Mój pokaz” (6 klasa, podsumowanie tematu 2: etapy tworzenia prezentacji, animacje obiektów,
# przejścia, ustawienia pokazu), krok 1: kładzie na pulpit ucznia folder z materiałami (6 obrazków
# zwierząt i fakty o nich) oraz plik z zadaniem. Poprzednie materiały zastępuje, prezentacji ucznia nie rusza.
#HEAD
if (Test-Path -LiteralPath $mat) { Remove-Item -LiteralPath $mat -Recurse -Force }
[void][IO.Directory]::CreateDirectory($mat)
$utf8 = New-Object Text.UTF8Encoding $true
function New-Text([string]$path, [string]$text) { [IO.File]::WriteAllText($path, $text.Replace("`r`n", "`n").Replace("`n", "`r`n"), $utf8) }

# Obrazek: duży symbol zwierzęcia (czcionka Segoe UI Emoji) i podpis. Gdyby symbolu zabrakło, zostaje podpis.
Add-Type -AssemblyName System.Drawing
function New-Animal([string]$name, [int]$code, [string]$bg) {
  $bmp = New-Object Drawing.Bitmap 800, 600
  $g = [Drawing.Graphics]::FromImage($bmp)
  try {
    $g.Clear([Drawing.ColorTranslator]::FromHtml($bg))
    $g.TextRenderingHint = [Drawing.Text.TextRenderingHint]::AntiAlias
    $fmt = New-Object Drawing.StringFormat
    $fmt.Alignment = [Drawing.StringAlignment]::Center; $fmt.LineAlignment = [Drawing.StringAlignment]::Center
    $big = New-Object Drawing.Font 'Segoe UI Emoji', 200
    $g.DrawString([char]::ConvertFromUtf32($code), $big, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF 0, 20, 800, 440), $fmt)
    $font = New-Object Drawing.Font 'Segoe UI', 54, ([Drawing.FontStyle]::Bold)
    $g.DrawString($name.ToUpper(), $font, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF 0, 450, 800, 130), $fmt)
    $big.Dispose(); $font.Dispose()
  } finally { $g.Dispose() }
  $bmp.Save((Join-Path $mat "$name.png"), [Drawing.Imaging.ImageFormat]::Png)
  $bmp.Dispose()
}
New-Animal 'Pingwin' 0x1F427 '#1F618D'
New-Animal 'Lew' 0x1F981 '#CA6F1E'
New-Animal 'Żółw' 0x1F422 '#1E8449'
New-Animal 'Lis' 0x1F98A '#BA4A00'
New-Animal 'Sowa' 0x1F989 '#6C3483'
New-Animal 'Delfin' 0x1F42C '#2874A6'

New-Text (Join-Path $mat 'fakty o zwierzętach.txt') @"
PINGWIN
- Nie umie latać, ale świetnie pływa: pod wodą osiąga nawet 30 km/h.
- Pingwin cesarski może nurkować na głębokość ponad 500 metrów.

LEW
- Ryk lwa słychać z odległości nawet 8 kilometrów.
- Lwy śpią lub odpoczywają do 20 godzin na dobę.

ŻÓŁW
- Niektóre żółwie lądowe żyją ponad 150 lat.
- Żółwie żyły na Ziemi już razem z dinozaurami.

LIS
- Lis słyszy, jak mysz porusza się pod śniegiem.
- Ogon pomaga mu utrzymać równowagę i grzeje go zimą.

SOWA
- Sowa może obrócić głowę aż o 270 stopni.
- Lata prawie bezgłośnie, dzięki specjalnym piórom.

DELFIN
- Delfiny śpią tylko jedną połową mózgu, druga czuwa.
- Każdy delfin ma swój własny gwizd, który działa jak imię.
"@

New-Text $task @"
MÓJ POKAZ

Prezentacja o zwierzętach (folder „Materiały - zwierzęta”).

1. Co najmniej 5 slajdów.
2. Pierwszy slajd: tytuł i Twoje imię.
3. Co najmniej 3 obrazki.
4. Przejście na każdym slajdzie.
5. Animacje obiektów na co najmniej 3 slajdach.
6. Co najmniej jedna animacja „Po poprzedniej” albo „Z poprzednią”.
7. Na ostatnim slajdzie przycisk, który wraca do pierwszego slajdu.
8. Slajdy zmieniają się same, po kilku sekundach.
Bonus: pokaz w pętli.

Zapisz na pulpicie jako: Moja prezentacja.odp
"@
$n = @(Get-ChildItem -LiteralPath $mat -File).Count
Write-Output "gotowe: Materiały - zwierzęta ($n plików), zadanie na pulpicie"
