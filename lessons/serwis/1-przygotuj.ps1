# Lekcja „Serwis komputerowy” (9 klasa, lekcja podsumowująca rozdział 1 „Oprogramowanie”), krok 1:
# na pulpicie ucznia: zadanie, pusty raport o komputerze, quiz, folder Materiały - serwis\Licencje
# (4 licencje do rozpoznania). Instaluje uczniowi „niepotrzebny program” Super Pasek (folder,
# skróty, wpis w Ustawienia → Aplikacje z dezinstalatorem). Zapamiętuje rozmiar tekstu (Clean Up go przywraca).
#HEAD
foreach ($p in @($mat, $task, $report, $quiz)) { if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force } }
[void][IO.Directory]::CreateDirectory($lic)
$utf8 = New-Object Text.UTF8Encoding $true
function New-Text([string]$path, [string]$text) { [IO.File]::WriteAllText($path, $text.Replace("`r`n", "`n").Replace("`n", "`r`n"), $utf8) }
foreach ($l in $Licenses) { New-Text (Join-Path $lic "$($l[0]) - licencja.txt") "$($l[0].ToUpper()): UMOWA LICENCYJNA`n`n$($l[2])`n" }

New-Text $task @"
SERWIS KOMPUTEROWY

1. Uzupełnij raport - serwis.txt: wpisz dane tego komputera.
2. Przeczytaj licencje w folderze Materiały - serwis\Licencje. Wpisz do raportu rodzaj każdej licencji.
3. Odpowiedz w raporcie: czy gra Galaxy 3D zadziała na tym komputerze?
4. Na komputerze jest niepotrzebny program Super Pasek. Odinstaluj go.
5. Klient słabo widzi. Powiększ tekst w systemie do co najmniej 125%.
6. Odpowiedz na pytania w pliku quiz - oprogramowanie.txt.
"@
New-Text $report @"
RAPORT SERWISOWY

Nazwa komputera:
System operacyjny (np. Windows 10 Home):
Wersja systemu (np. 21H2):
Typ systemu (32 czy 64 bity):
Zainstalowana pamięć RAM (GB):
Karta graficzna:
Wersja sterownika karty graficznej:
Karta sieciowa:

LICENCJE (komercyjna, shareware, freeware albo open source)
PhotoMax Pro:
OpenPaint:
FreeZip Lite:
Biuro Office 2026:

KOMPATYBILNOŚĆ
$Galaxy
Czy zadziała na tym komputerze (tak / nie)?
Odpowiedź:
"@
New-Text $quiz @"
QUIZ: OPROGRAMOWANIE
Wpisz literę po słowie Odpowiedź. Zapisz plik.

1. Program, dzięki któremu system może korzystać z urządzenia (np. drukarki), to:
   A) sterownik     B) antywirus     C) edytor tekstu
   Odpowiedź:

2. Windows, Linux i Android to:
   A) programy użytkowe     B) systemy operacyjne     C) sterowniki
   Odpowiedź:

3. Licencja open source pozwala:
   A) używać programu tylko 30 dni     B) używać programu tylko na jednym komputerze     C) oglądać i zmieniać kod programu
   Odpowiedź:

4. Program shareware:
   A) można używać za darmo przez jakiś czas, potem trzeba zapłacić     B) zawsze jest darmowy i ma otwarty kod     C) jest częścią Windows
   Odpowiedź:

5. Program najlepiej usunąć z komputera przez:
   A) usunięcie skrótu z pulpitu     B) Ustawienia → Aplikacje     C) Kosz
   Odpowiedź:

6. Program jest zgodny (kompatybilny) z komputerem, jeśli:
   A) działa z tym systemem i sprzętem     B) jest najnowszy     C) jest darmowy
   Odpowiedź:

7. System informacyjny to:
   A) tylko komputer     B) ludzie, dane, sprzęt i programy, które razem zbierają i przetwarzają informacje     C) strona internetowa
   Odpowiedź:

8. Lupa, Narrator i klawisze trwałe to:
   A) gry     B) sterowniki     C) ułatwienia dostępu
   Odpowiedź:
"@

# Super Pasek: „program” ucznia z prawdziwym dezinstalatorem (Ustawienia → Aplikacje, Panel sterowania).
Mount-Hive
try {
  foreach ($p in @($App, $AppLnk, $AppMenu)) { if (Test-Path -LiteralPath $p) { Remove-Item -LiteralPath $p -Recurse -Force } }
  [void][IO.Directory]::CreateDirectory($App)
  New-Text (Join-Path $App 'reklama.txt') "SUPER PASEK WYSZUKIWANIA 3.1`n`nSzukaj szybciej! Kup wersję PREMIUM za 199 zł!`nNajlepsze oferty tylko dziś!!!`n"
  $q = { param($s) "'" + $s.Replace("'", "''") + "'" }
  New-Text (Join-Path $App 'odinstaluj.ps1') @"
Remove-Item -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\SuperPasek' -Recurse -Force -ErrorAction SilentlyContinue
foreach (`$p in @($(& $q $AppLnk), $(& $q $AppMenu), (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Super Pasek - szukaj!.lnk'))) { Remove-Item -LiteralPath `$p -Force -ErrorAction SilentlyContinue }
Add-Type -AssemblyName System.Windows.Forms
[void][Windows.Forms.MessageBox]::Show('Super Pasek Wyszukiwania został odinstalowany.', 'Super Pasek')
Set-Location `$env:TEMP
Remove-Item -LiteralPath $(& $q $App) -Recurse -Force -ErrorAction SilentlyContinue
"@
  $ws = New-Object -ComObject WScript.Shell
  foreach ($l in @($AppLnk, $AppMenu)) {
    [void][IO.Directory]::CreateDirectory((Split-Path $l))
    $s = $ws.CreateShortcut($l)
    $s.TargetPath = Join-Path $env:WINDIR 'System32\notepad.exe'
    $s.Arguments = '"' + (Join-Path $App 'reklama.txt') + '"'
    $s.IconLocation = Join-Path $env:WINDIR 'System32\shell32.dll,22'
    $s.Save()
  }
  if (Test-Path -LiteralPath $AppKey) { Remove-Item -LiteralPath $AppKey -Recurse -Force }
  New-Item -Path $AppKey -Force | Out-Null
  $ps = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
  $vals = [ordered]@{
    DisplayName = 'Super Pasek Wyszukiwania'; DisplayVersion = '3.1.4'; Publisher = 'Super Soft Ltd.'
    InstallDate = (Get-Date).ToString('yyyyMMdd'); InstallLocation = $App; DisplayIcon = (Join-Path $env:WINDIR 'System32\shell32.dll,22')
    UninstallString = "`"$ps`" -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$(Join-Path $App 'odinstaluj.ps1')`""
  }
  foreach ($k in $vals.Keys) { New-ItemProperty -LiteralPath $AppKey -Name $k -Value $vals[$k] -PropertyType String -Force | Out-Null }
  foreach ($k in @('NoModify', 'NoRepair')) { New-ItemProperty -LiteralPath $AppKey -Name $k -Value 1 -PropertyType DWord -Force | Out-Null }
  New-ItemProperty -LiteralPath $AppKey -Name EstimatedSize -Value 2048 -PropertyType DWord -Force | Out-Null
  $scale = Text-Scale
} finally { Dismount-Hive }

[void][IO.Directory]::CreateDirectory((Split-Path $state))
$old = $null
try { $old = Get-Content -LiteralPath $state -Raw -Encoding UTF8 | ConvertFrom-Json } catch { }
# Rozmiar tekstu sprzed lekcji: przy drugim Prepare zostaje ten z pierwszego.
$keep = if ($old -and $old.scale) { [int]$old.scale } else { $scale }
@{ t = (Get-Date).ToUniversalTime().ToString('o'); scale = $keep } | ConvertTo-Json | Set-Content -LiteralPath $state -Encoding UTF8
Write-Output "gotowe: zadanie, raport, quiz, Licencje, Super Pasek zainstalowany (tekst teraz: $scale%)"
