# Lekcja „Audyt bezpieczeństwa”, krok 1: psuje komputer ucznia w 6 miejscach, kładzie na pulpit
# plik z zadaniem i testem. Zapisuje ustawienia Eksploratora (Clean Up je przywróci).
#HEAD
$msg = @()
$utf8 = New-Object Text.UTF8Encoding $true
function Save-Text([string]$path, [string]$text) {
  [IO.File]::WriteAllText($path, ($text -replace "`r?`n", "`r`n"), $utf8)
}

# Kosz: bez plików poprzedniej klasy.
foreach ($x in @(Bin-Items | Where-Object { Ours-InBin $_ })) { Remove-Item -LiteralPath $x.R, $x.I -Recurse -Force -ErrorAction SilentlyContinue }
foreach ($p in @($task, $pass, $inv, $spy, $noteDir) + @(Data-Files | ForEach-Object { $_.FullName })) {
  if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force }
}

Mount-Hive
try {
  if (Test-Path $snapF) {
    $msg += "uwaga: zostawiam zapis ustawień z $((Get-Item $snapF).LastWriteTime.ToString('dd.MM HH:mm')) (poprzednia lekcja bez Clean Up)"
  } else {
    $snap = foreach ($n in 'HideFileExt', 'Hidden') { [pscustomobject]@{ n = $n; v = Val $AdvKey $n } }
    [IO.File]::WriteAllText($snapF, (ConvertTo-Json @($snap)))
  }
  if (-not (Test-Path -LiteralPath "$R\$AdvKey")) { New-Item -Path "$R\$AdvKey" -Force | Out-Null }
  New-ItemProperty -LiteralPath "$R\$AdvKey" -Name HideFileExt -PropertyType DWord -Value 1 -Force | Out-Null
  New-ItemProperty -LiteralPath "$R\$AdvKey" -Name Hidden -PropertyType DWord -Value 2 -Force | Out-Null
  if (-not (Test-Path -LiteralPath "$R\$RunKey")) { New-Item -Path "$R\$RunKey" -Force | Out-Null }
  New-ItemProperty -LiteralPath "$R\$RunKey" -Name $RunName -PropertyType String -Value "`"$env:windir\System32\notepad.exe`" `"$note`"" -Force | Out-Null
  Remove-ItemProperty -LiteralPath "$R\$ApprKey" -Name $RunName -ErrorAction SilentlyContinue
} finally { Dismount-Hive }

foreach ($d in $down, $docs, $noteDir) { [void][IO.Directory]::CreateDirectory($d) }

Save-Text $pass @'
MOJE HASŁA (żeby nie zapomnieć)

poczta:    basia.kowal1975@poczta.pl    Basia1975!
bank:      login 48210937               Kotek2015
Facebook:  basia.kowal1975@poczta.pl    Basia1975!
'@

# Fałszywa faktura: tekst z rozszerzeniem .exe, Windows go nie uruchomi.
Save-Text $inv "To nie jest faktura, tylko program udający plik PDF.`nTen plik jest nieszkodliwy: to ćwiczenie z lekcji o bezpieczeństwie.`n"

[void][IO.Directory]::CreateDirectory($spy)
Save-Text (Join-Path $spy 'klawisze.log') @'
[07:58] Edge: poczta.pl            login: basia.kowal1975   hasło: Basia1975!
[08:03] Edge: bank                 login: 48210937          hasło: Kotek2015
[08:41] Edge: kod SMS: 572 019
'@
(Get-Item -LiteralPath (Join-Path $spy 'klawisze.log') -Force).Attributes = 'Hidden'
(Get-Item -LiteralPath $spy -Force).Attributes = 'Hidden, Directory'

Save-Text $note @'
!!! UWAGA !!!  WINDOWS DEFENDER: WYKRYTO 3 WIRUSY

Twój komputer został zablokowany. NIE WYŁĄCZAJ GO!

Zadzwoń natychmiast do pomocy technicznej Microsoft: 22 000 00 00

(To ćwiczenie z lekcji. Prawdziwy Windows nigdy nie każe dzwonić pod numer z okienka.)
'@

# ODT: mimetype bez kompresji jako pierwszy.
Add-Type -AssemblyName System.IO.Compression
$lines = @(
  'Klasa 2B: dane uczniów (do wycieczki)',
  '1. Anna Nowak, PESEL 09241503428, tel. mamy 601 234 567, ul. Lipowa 4/2',
  '2. Jakub Wiśniewski, PESEL 09280711352, tel. taty 698 112 340, ul. Polna 17',
  '3. Zofia Wójcik, PESEL 09310208864, tel. mamy 512 909 118, os. Słoneczne 3/45',
  '4. Szymon Kamiński, PESEL 09252204691, tel. mamy 731 455 020, ul. Długa 88/1',
  'Uczulenia: Zofia (orzechy), Szymon (penicylina).',
  'Dane fikcyjne, przygotowane na lekcję.')
$x = '<?xml version="1.0" encoding="UTF-8"?><office:document-content xmlns:office="urn:oasis:names:tc:opendocument:xmlns:office:1.0" xmlns:text="urn:oasis:names:tc:opendocument:xmlns:text:1.0" office:version="1.2"><office:body><office:text>'
$x += '<text:h text:outline-level="1">' + [Security.SecurityElement]::Escape($lines[0]) + '</text:h>'
foreach ($l in $lines[1..($lines.Count - 1)]) { $x += '<text:p>' + [Security.SecurityElement]::Escape($l) + '</text:p>' }
$x += '</office:text></office:body></office:document-content>'
$man = '<?xml version="1.0" encoding="UTF-8"?><manifest:manifest xmlns:manifest="urn:oasis:names:tc:opendocument:xmlns:manifest:1.0" manifest:version="1.2"><manifest:file-entry manifest:full-path="/" manifest:media-type="application/vnd.oasis.opendocument.text"/><manifest:file-entry manifest:full-path="content.xml" manifest:media-type="text/xml"/></manifest:manifest>'
$fs = [IO.File]::Open($odt, 'Create')
try {
  $z = New-Object IO.Compression.ZipArchive $fs, ([IO.Compression.ZipArchiveMode]::Create)
  try {
    foreach ($e in @(@('mimetype', 'application/vnd.oasis.opendocument.text', 'NoCompression'), @('META-INF/manifest.xml', $man, 'Optimal'), @('content.xml', $x, 'Optimal'))) {
      $s = $z.CreateEntry($e[0], [IO.Compression.CompressionLevel]$e[2]).Open()
      $b = (New-Object Text.UTF8Encoding $false).GetBytes($e[1]); $s.Write($b, 0, $b.Length); $s.Dispose()
    }
  } finally { $z.Dispose() }
} finally { $fs.Dispose() }

Save-Text $task @'
AUDYT BEZPIECZEŃSTWA

Komputer pani Basi, księgowej, ma 6 problemów. Jesteś audytorem: napraw je.

CZĘŚĆ 1. NAPRAW KOMPUTER

1. Na pulpicie leży plik hasła.txt. Hasła nie mogą leżeć w zwykłym pliku.
   Usuń go na zawsze: tak, żeby nie dało się go przywrócić z Kosza.
2. Włącz pokazywanie rozszerzeń plików
   (Eksplorator plików, karta Widok, „Rozszerzenia nazw plików”).
3. W folderze Pobrane jest „faktura”. Sprawdź jej prawdziwe rozszerzenie.
   NIE uruchamiaj jej! Usuń ją.
4. Ktoś ukrył w folderze Dokumenty program szpiegujący, który zapisuje
   naciśnięte klawisze. Włącz pokazywanie ukrytych elementów (karta Widok),
   znajdź jego folder i usuń go.
5. Przy każdym logowaniu otwiera się okno z fałszywym ostrzeżeniem.
   Wyłącz to w Menedżerze zadań (Ctrl+Shift+Esc), karta Uruchamianie.
   Wskazówka: kliknij prawym przyciskiem nagłówek kolumn i włącz „Wiersz polecenia”.
6. Plik dane uczniów.odt na pulpicie zawiera dane osobowe. Zapisz go z hasłem:
   LibreOffice, Plik, Zapisz jako, zaznacz „Zapisz z hasłem”, ta sama nazwa.
   Hasło: min. 12 znaków, małe i wielkie litery, cyfry, znaki specjalne.

CZĘŚĆ 2. ZAGROŻENIA
Dopasuj nazwę do opisu. Wpisz literę po znaku =

A wirus   B robak   C koń trojański   D ransomware
E keylogger   F spyware   G phishing   H adware

1. Szyfruje pliki i żąda okupu za ich odblokowanie. =
2. Zapisuje wszystkie naciśnięte klawisze, także hasła. =
3. Udaje przydatny program, a w tle robi coś szkodliwego. =
4. Dopisuje się do innych plików i uruchamia się razem z nimi. =
5. Sam rozsyła swoje kopie przez sieć, bez udziału człowieka. =
6. Fałszywa wiadomość lub strona, która wyłudza hasło albo dane karty. =
7. Po cichu zbiera informacje o użytkowniku i wysyła je dalej. =
8. Wyświetla natrętne reklamy. =

CZĘŚĆ 3. OSZUSTWO CZY NIE?
Wpisz po znaku =  TAK (to oszustwo) albo NIE

9. SMS: „Twoja paczka czeka. Dopłać 1,29 zł: inpost-dostawa.top/pl” =
10. Wiadomość od wychowawczyni w e-dzienniku, który otworzyłeś sam,
    wpisując adres. Przypomina o wycieczce. =
11. E-mail: „Twoje konto bankowe zostanie zablokowane w ciągu 24 h.
    Zaloguj się tutaj: bank-weryfikacja.com” =
12. Powiadomienie w aplikacji banku, zainstalowanej ze sklepu: potwierdź
    przelew 50 zł, który przed chwilą sam zleciłeś. =
13. Kolega na Messengerze: „Zagłosuj na mnie w konkursie! Podaj tylko
    numer telefonu i kod, który przyjdzie SMS-em” =
14. Okienko w przeglądarce: „Microsoft: wykryto wirusa! Zadzwoń natychmiast
    pod 22 000 00 00” =

Na koniec zapisz ten plik: Ctrl+S.
'@

# Ostrzeżenie od razu w sesji ucznia.
$on = [bool](Get-CimInstance Win32_Process -Filter "Name='explorer.exe'" | Where-Object { (Invoke-CimMethod -InputObject $_ -MethodName GetOwner).User -eq $st })
if ($on) {
  $tn = 'labctl-sec-note'
  $pr = New-ScheduledTaskPrincipal -GroupId ((New-Object Security.Principal.SecurityIdentifier 'S-1-5-32-545').Translate([Security.Principal.NTAccount]).Value) -RunLevel Limited
  $ac = New-ScheduledTaskAction -Execute "$env:windir\System32\notepad.exe" -Argument "`"$note`""
  Register-ScheduledTask -TaskName $tn -Principal $pr -Action $ac -Force | Out-Null
  Start-ScheduledTask -TaskName $tn
  Start-Sleep -Seconds 2
  # Bez /end: zamknąłby Notatnik.
  & schtasks.exe /delete /tn $tn /f 2>&1 | Out-Null
}
$msg = @('gotowe: 6 problemów, ZADANIE na pulpicie' + $(if ($on) { ', ostrzeżenie otwarte' } else { ', uczeń niezalogowany' })) + $msg
if (-not (Test-Path "$env:ProgramFiles\LibreOffice\program\soffice.exe")) { $msg += 'uwaga: brak LibreOffice, zadanie 6 nie zadziała (Setup, Programs)' }
$msg | ForEach-Object { Write-Output $_ }
