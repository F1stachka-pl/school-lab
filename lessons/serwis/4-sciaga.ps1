# Krok 4: kładzie na pulpit ucznia „ZADANIE - serwis.html”: zadanie z polami do odhaczenia,
# przyciskami „Jak to zrobić?” (Windows 10) i kolorową ściągą (gdzie szukać, licencje)
# i otwiera ją w Edge w sesji ucznia. Prace ucznia zostają bez zmian. Clean Up też ją usuwa.
#HEAD
if (-not (Test-Path -LiteralPath $report)) { Write-Output 'brak pliku raport - serwis.txt: najpierw Prepare'; return }
$sheet = Join-Path $desk 'ZADANIE - serwis.html'
[IO.File]::WriteAllText($sheet, @'
<!DOCTYPE html>
<html lang="pl">
<head>
<meta charset="utf-8">
<title>Zadanie: Serwis komputerowy</title>
<style>
  body { font-family: Segoe UI, sans-serif; max-width: 1000px; margin: 24px auto; padding: 0 20px; color: #222; background: #fafaf7; font-size: 19px; }
  h1 { color: #16a085; margin-bottom: 6px; }
  h2 { margin-top: 30px; border-bottom: 3px solid #ddd; padding-bottom: 4px; }
  .row { display: flex; gap: 14px; flex-wrap: wrap; }
  .f { flex: 1; min-width: 170px; padding: 14px; border-radius: 12px; color: white; }
  .f b { font-size: 24px; display: block; margin-bottom: 4px; }
  .l1 { background: #c0392b; } .l2 { background: #e67e22; } .l3 { background: #27ae60; } .l4 { background: #2980b9; }
  .step { background: white; border-left: 8px solid #16a085; border-radius: 8px; padding: 12px 16px; margin: 10px 0; box-shadow: 0 1px 3px #0002; }
  .m { display: inline-block; background: #eef2f7; border: 1px solid #c8d0dc; border-radius: 6px; padding: 2px 9px; margin: 2px; font-weight: 600; }
  .ar { color: #999; margin: 0 4px; }
  .key { display: inline-block; background: #333; color: white; border-radius: 6px; padding: 2px 10px; font-family: Consolas, monospace; }
  .box { background: #fff7d6; border: 2px dashed #e1b12c; border-radius: 12px; padding: 12px 16px; margin-top: 10px; }
  .task { background: white; border-radius: 12px; padding: 8px 18px; border: 3px solid #16a085; }
  .task label { display: block; padding: 7px 4px; cursor: pointer; }
  .task input { width: 22px; height: 22px; vertical-align: middle; margin-right: 10px; }
  .task input:checked + span { color: #27ae60; text-decoration: line-through; }
  .n { display: inline-block; min-width: 30px; height: 30px; line-height: 30px; text-align: center; border-radius: 15px; background: #16a085; color: white; font-weight: 700; margin-right: 8px; font-style: normal; padding: 0 4px; }
  .t { border-bottom: 1px solid #eee; padding: 4px 0 8px; }
  .t:last-child { border: none; }
  details { margin: 0 0 0 52px; }
  summary { color: #2980b9; cursor: pointer; font-weight: 600; font-size: 17px; }
  details ol { background: #eef6fc; border-radius: 8px; padding: 10px 10px 10px 34px; margin: 6px 0; }
  details li { margin: 5px 0; }
</style>
</head>
<body>
<h1>Zadanie: Serwis komputerowy</h1>
<p>Jesteś serwisantem. Zrób zadania po kolei. Kliknij <b>Jak to zrobić?</b>, gdy nie wiesz. Gotowe zadanie odhacz ✔.</p>
<div class="task">
  <div class="t"><label><input type="checkbox"><span><i class="n">1</i>Otwórz plik <b>raport - serwis.txt</b> na pulpicie. Będziesz w nim wpisywać odpowiedzi.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li>Kliknij dwa razy plik <b>raport - serwis</b> na pulpicie. Otworzy się Notatnik.</li><li>Odpowiedź wpisuj <b>po dwukropku</b> w tej samej linii, np. <i>Nazwa komputera: PC-05</i>.</li><li>Co jakiś czas zapisuj: <span class="key">Ctrl</span> + <span class="key">S</span>.</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">2–5</i>Wpisz: <b>nazwę komputera</b>, <b>system</b> (np. Windows 10 Home), <b>wersję</b> (np. 21H2), <b>typ systemu</b> (32 czy 64 bity) i <b>pamięć RAM</b>.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li>Naciśnij <span class="key">Win</span> + <span class="key">Pause</span>. Albo: <span class="m">Start</span><span class="ar">▶</span><span class="m">Ustawienia</span><span class="ar">▶</span><span class="m">System</span><span class="ar">▶</span><span class="m">Informacje</span> (na dole listy po lewej).</li><li><b>Nazwa urządzenia</b> to nazwa komputera.</li><li><b>Zainstalowana pamięć RAM</b>: np. 8,00 GB.</li><li><b>Typ systemu</b>: np. 64-bitowy system operacyjny.</li><li>Niżej, w części <b>Specyfikacja systemu Windows</b>: <b>Wersja</b> albo <b>Edycja</b> (np. Windows 10 Pro) i druga <b>Wersja</b> (np. 22H2).</li><li>Przepisz do raportu. Nie zgaduj: sprawdź na <b>tym</b> komputerze.</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">6–7</i>Wpisz <b>kartę graficzną</b> i <b>wersję jej sterownika</b>.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li>Kliknij <b>prawym</b> przyciskiem na <span class="m">Start</span> (albo <span class="key">Win</span> + <span class="key">X</span>) i wybierz <span class="m">Menedżer urządzeń</span>.</li><li>Kliknij strzałkę ▶ przy <b>Karty graficzne</b>. Nazwa pod spodem to karta graficzna, np. Intel(R) UHD Graphics 620.</li><li>Kliknij tę kartę <b>dwa razy</b>, otwórz zakładkę <span class="m">Sterownik</span>.</li><li>Przepisz <b>Wersja sterownika</b>, np. 27.20.100.8935.</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">8</i>Wpisz <b>kartę sieciową</b>.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li>W <b>Menedżerze urządzeń</b> kliknij strzałkę ▶ przy <b>Karty sieciowe</b>.</li><li>Przepisz nazwę karty, np. Realtek PCIe GbE Family Controller albo Intel(R) Wi-Fi 6 AX201.</li><li>Jest kilka? Wybierz tę z „Ethernet”, „GbE” albo „Wi-Fi” w nazwie, nie „WAN Miniport”.</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">9–12</i>Przeczytaj licencje 4 programów i wpisz rodzaj każdej: <b>komercyjna</b>, <b>shareware</b>, <b>freeware</b> albo <b>open source</b>.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li>Otwórz folder <b>Materiały - serwis</b>, potem <b>Licencje</b>.</li><li>Kliknij dwa razy pierwszy plik i przeczytaj. Szukaj słów: ile kosztuje? Czy można za darmo? Jak długo? Czy kod jest otwarty?</li><li>Porównaj ze ściągą „Licencje” na dole tej strony.</li><li>Wpisz do raportu <b>jedno</b> słowo przy każdym programie. Dwa rodzaje naraz to błąd.</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">13</i>Czy gra <b>Galaxy 3D</b> zadziała na tym komputerze? Wpisz <b>tak</b> albo <b>nie</b>.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li>W raporcie przeczytaj, czego wymaga gra: system, bity, pamięć RAM.</li><li>Porównaj z tym, co wpisałeś w zadaniach 2–5 (system, typ systemu, RAM).</li><li>Wszystko się zgadza? Wpisz <b>tak</b>. Czegoś brakuje, np. za mało RAM? Wpisz <b>nie</b>.</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">14</i>Na komputerze jest niepotrzebny program <b>Super Pasek</b>. Odinstaluj go.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li><span class="m">Start</span><span class="ar">▶</span><span class="m">Ustawienia</span><span class="ar">▶</span><span class="m">Aplikacje</span>.</li><li>Na liście <b>Aplikacje i funkcje</b> znajdź <b>Super Pasek Wyszukiwania</b> (możesz wpisać „Super” w polu wyszukiwania).</li><li>Kliknij go, potem <span class="m">Odinstaluj</span> i jeszcze raz <span class="m">Odinstaluj</span>.</li><li>Uwaga: usunięcie <b>skrótu</b> z pulpitu to <b>nie</b> jest odinstalowanie!</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">15</i>Klient słabo widzi. Powiększ tekst w systemie do co najmniej <b>125%</b>.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li>Naciśnij <span class="key">Win</span> + <span class="key">U</span>. Albo: <span class="m">Ustawienia</span><span class="ar">▶</span><span class="m">Ułatwienia dostępu</span><span class="ar">▶</span><span class="m">Ekran</span>.</li><li>Na górze jest <b>Powiększ tekst</b>. Przesuń suwak w prawo, aż pokaże <b>125%</b> albo więcej.</li><li>Kliknij <span class="m">Zastosuj</span>. Poczekaj chwilę: ekran zrobi się niebieski i wróci.</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">Q</i>Odpowiedz na pytania w pliku <b>quiz - oprogramowanie.txt</b>.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li>Kliknij dwa razy plik <b>quiz - oprogramowanie</b> na pulpicie.</li><li>Po każdym słowie <b>Odpowiedź:</b> wpisz literę A, B albo C.</li><li>Zapisz: <span class="key">Ctrl</span> + <span class="key">S</span>. Bez zapisu nie ma punktów!</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">✔</i>Na koniec zapisz raport: <span class="key">Ctrl</span> + <span class="key">S</span>.</span></label></div>
</div>

<h1 style="margin-top:40px">Ściąga: serwis</h1>

<h2>Gdzie szukać</h2>
<div class="step">Informacje o komputerze: <span class="key">Win</span> + <span class="key">Pause</span><span class="ar">▶</span>nazwa, RAM, typ systemu, wersja Windows</div>
<div class="step">Menedżer urządzeń: <span class="key">Win</span> + <span class="key">X</span><span class="ar">▶</span><span class="m">Menedżer urządzeń</span><span class="ar">▶</span>Karty graficzne, Karty sieciowe</div>
<div class="step">Sterownik: urządzenie (dwa razy)<span class="ar">▶</span><span class="m">Sterownik</span><span class="ar">▶</span>Wersja sterownika</div>
<div class="step">Odinstaluj program: <span class="m">Ustawienia</span><span class="ar">▶</span><span class="m">Aplikacje</span><span class="ar">▶</span>program<span class="ar">▶</span><span class="m">Odinstaluj</span></div>
<div class="step">Ułatwienia dostępu: <span class="key">Win</span> + <span class="key">U</span><span class="ar">▶</span><span class="m">Ekran</span><span class="ar">▶</span>Powiększ tekst</div>

<h2>Licencje</h2>
<div class="row">
  <div class="f l1"><b>komercyjna</b>trzeba kupić, żeby używać</div>
  <div class="f l2"><b>shareware</b>za darmo na próbę (np. 30 dni), potem trzeba zapłacić</div>
  <div class="f l3"><b>freeware</b>za darmo na zawsze, ale kodu nie wolno zmieniać</div>
  <div class="f l4"><b>open source</b>za darmo, kod jest otwarty: można go oglądać i zmieniać</div>
</div>

<h2>Oprogramowanie</h2>
<div class="row">
  <div class="f l4"><b>systemowe</b>system operacyjny (Windows, Linux, Android) i sterowniki</div>
  <div class="f l3"><b>użytkowe</b>do pracy i zabawy: edytor tekstu, przeglądarka, gry</div>
  <div class="f l2"><b>narzędziowe</b>do tworzenia programów i dbania o komputer</div>
</div>
<div class="box"><b>Sterownik</b> to program, dzięki któremu system umie korzystać z urządzenia (karta graficzna, drukarka). <b>Zgodny (kompatybilny)</b> program działa z tym systemem i tym sprzętem.</div>
</body>
</html>
'@, (New-Object Text.UTF8Encoding $true))
$msg = 'gotowe: ZADANIE - serwis.html'
$edge = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if ($edge) {
  $grp = (New-Object Security.Principal.SecurityIdentifier 'S-1-5-32-545').Translate([Security.Principal.NTAccount]).Value
  $tn = 'labctl-serwis-sciaga'
  $ac = New-ScheduledTaskAction -Execute $edge -Argument "`"$sheet`""
  Register-ScheduledTask -TaskName $tn -Principal (New-ScheduledTaskPrincipal -GroupId $grp -RunLevel Limited) -Action $ac -Force | Out-Null
  Start-ScheduledTask -TaskName $tn
  Start-Sleep -Seconds 3
  & schtasks.exe /delete /tn $tn /f 2>&1 | Out-Null
  $msg += ', otwarta w Edge'
}
Write-Output $msg
