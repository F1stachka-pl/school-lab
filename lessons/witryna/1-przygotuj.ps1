# Lekcja „Witryna”, krok 1: tworzy na pulpicie ucznia folder „Witryna” (dane.txt z tekstami,
# ściąga.html z nowymi znacznikami, 3 zdjęcia, puste index.html, plan.html, kontakt.html, styl.css)
# i plik z zadaniem. Gdy uczeń jest zalogowany, otwiera folder w VS Code i ściągę w Edge. Poprzedni folder zastępuje.
#HEAD
foreach ($p in $site, $task) { if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force } }
[void][IO.Directory]::CreateDirectory($site)
$bom = New-Object Text.UTF8Encoding $true

Save-Text (Join-Path $site 'dane.txt') @'
=== STRONA GŁÓWNA (index.html) ===

Wycieczka klasowa do Krakowa

Od 12 do 14 maja jedziemy do Krakowa. Zobaczymy Wawel, Rynek Główny,
Kazimierz i Kopiec Kościuszki. Śpimy w hostelu przy ulicy Długiej.

Kraków to dawna stolica Polski. Więcej o mieście:
https://pl.wikipedia.org/wiki/Kraków

Zdjęcia: wawel.jpg, rynek.jpg, smok.jpg

=== PLAN WYCIECZKI (plan.html) ===

Dzień | Godzina | Co robimy | Miejsce

Dzień 1 | 7:00  | Wyjazd spod szkoły          | parking szkolny
Dzień 1 | 12:00 | Zakwaterowanie              | hostel, ul. Długa
Dzień 1 | 14:00 | Spacer i Sukiennice         | Rynek Główny
Dzień 1 | 19:00 | Kolacja                     | hostel

Dzień 2 | 9:00  | Zwiedzanie zamku            | Wawel
Dzień 2 | 13:00 | Smocza Jama                 | Wawel
Dzień 2 | 16:00 | Spacer z przewodnikiem      | Kazimierz

Dzień 3 | 9:00  | Wejście na kopiec           | Kopiec Kościuszki
Dzień 3 | 12:00 | Obiad                       | Rynek Główny
Dzień 3 | 14:00 | Powrót, przyjazd ok. 19:00  | parking szkolny

Co zabrać:
legitymacja szkolna
wygodne buty
kurtka przeciwdeszczowa
ładowarka do telefonu
kieszonkowe

=== KONTAKT (kontakt.html) ===

Wychowawczyni: Anna Nowak
E-mail: wycieczka@klasa.lab
Telefon: 123 456 789
Zbiórka: parking szkolny, 12 maja, 6:45
'@ $bom
foreach ($p in $Pages + 'styl.css') { Save-Text (Join-Path $site $p) '' $utf8 }

Add-Type -AssemblyName System.Drawing
foreach ($img in @(@('wawel.jpg', '#8e44ad', 'WAWEL'), @('rynek.jpg', '#c0392b', 'RYNEK'), @('smok.jpg', '#27ae60', 'SMOK'))) {
  $bmp = New-Object Drawing.Bitmap 1200, 800
  $g = [Drawing.Graphics]::FromImage($bmp)
  $g.Clear([Drawing.ColorTranslator]::FromHtml($img[1]))
  $g.TextRenderingHint = [Drawing.Text.TextRenderingHint]::AntiAlias
  $f = New-Object Drawing.Font 'Segoe UI', 110, ([Drawing.FontStyle]::Bold)
  $fmt = New-Object Drawing.StringFormat
  $fmt.Alignment = [Drawing.StringAlignment]::Center; $fmt.LineAlignment = [Drawing.StringAlignment]::Center
  $g.DrawString($img[2], $f, [Drawing.Brushes]::White, (New-Object Drawing.RectangleF 0, 0, 1200, 800), $fmt)
  $f.Dispose(); $g.Dispose()
  $bmp.Save((Join-Path $site $img[0]), [Drawing.Imaging.ImageFormat]::Jpeg); $bmp.Dispose()
}

Save-Sciaga

Save-Text $task @'
WITRYNA: WYCIECZKA DO KRAKOWA

Folder „Witryna”: teksty w dane.txt i zdjęcia. Zrób z nich witrynę z trzech stron.

1. Trzy strony: index.html, plan.html, kontakt.html. Każda ma inny tytuł karty.
2. Na każdej stronie menu: linki do wszystkich trzech stron.
3. plan.html: plan wycieczki jako tabela z wierszem nagłówków.
4. Lista numerowana: co zabrać.
5. Link do Wikipedii, który otwiera się w nowej karcie.
6. kontakt.html: link, który od razu otwiera nowy e-mail do wychowawczyni.
7. Na górze plan.html: Dzień 1, Dzień 2, Dzień 3. Kliknięcie przenosi do tego dnia w tabeli.
8. Zdjęcie, które jest linkiem: kliknięcie otwiera to zdjęcie w pełnym rozmiarze.
9. Jeden plik styl.css podłączony do wszystkich trzech stron.
10. W styl.css: tabela z ramkami.

'@ $bom

$msg = @('gotowe: folder „Witryna”, zadanie na pulpicie')
if (-not $Code) { $msg += 'uwaga: brak VS Code (Setup, Programs, Visual Studio Code, Send)' }
# VS Code bez pytania o zaufanie i bez karty powitalnej, tylko gdy uczeń nie ma jeszcze własnych ustawień.
if ($Code -and -not (Test-Path -LiteralPath $vsSet)) {
  [void][IO.Directory]::CreateDirectory((Split-Path $vsSet))
  [IO.File]::WriteAllText($vsSet, "{`r`n  `"security.workspace.trust.enabled`": false,`r`n  `"workbench.startupEditor`": `"none`"`r`n}`r`n", $utf8)
  Set-Content -LiteralPath $mark -Value $vsSet
}
# Gdy uczeń jest zalogowany: folder w VS Code, ściąga w Edge (zadanie w Harmonogramie dla grupy Użytkownicy).
$on = [bool](Get-CimInstance Win32_Process -Filter "Name='explorer.exe'" | Where-Object { (Invoke-CimMethod -InputObject $_ -MethodName GetOwner).User -eq $st })
if ($on) {
  $grp = (New-Object Security.Principal.SecurityIdentifier 'S-1-5-32-545').Translate([Security.Principal.NTAccount]).Value
  $edge = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
  $runs = @()
  if ($Code) { $runs += , @($Code, "`"$site`" `"$(Join-Path $site 'dane.txt')`"") }
  if ($edge) { $runs += , @($edge, "`"$(Join-Path $site 'ściąga.html')`"") }
  $i = 0
  foreach ($r in $runs) {
    $tn = "labctl-witryna-$i"; $i++
    $ac = New-ScheduledTaskAction -Execute $r[0] -Argument $r[1]
    Register-ScheduledTask -TaskName $tn -Principal (New-ScheduledTaskPrincipal -GroupId $grp -RunLevel Limited) -Action $ac -Force | Out-Null
    Start-ScheduledTask -TaskName $tn
  }
  Start-Sleep -Seconds 3
  # Bez /end: zamknąłby otwarte programy. schtasks /f nigdy nie pyta.
  for ($j = 0; $j -lt $i; $j++) { & schtasks.exe /delete /tn "labctl-witryna-$j" /f 2>&1 | Out-Null }
  $msg[0] += ', otwarte VS Code i ściąga'
} else { $msg[0] += ', uczeń niezalogowany' }
$msg | ForEach-Object { Write-Output $_ }
