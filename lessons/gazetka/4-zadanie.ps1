# Krok 4: kładzie na pulpit ucznia „ZADANIE - gazetka.html”: zadanie z polami do odhaczenia i kolorową
# ściągę (programy, zapisywanie, foldery, skrót) i otwiera ją w Edge. Prace ucznia zostają bez zmian.
#HEAD
$sheet = Join-Path $desk 'ZADANIE - gazetka.html'
[IO.File]::WriteAllText($sheet, @'
<!DOCTYPE html>
<html lang="pl">
<head>
<meta charset="utf-8">
<title>Zadanie: Gazetka klasowa</title>
<style>
  body { font-family: Segoe UI, sans-serif; max-width: 1000px; margin: 24px auto; padding: 0 20px; color: #222; background: #fafaf7; font-size: 19px; }
  h1 { color: #c0392b; margin-bottom: 6px; }
  h2 { margin-top: 30px; border-bottom: 3px solid #ddd; padding-bottom: 4px; }
  .row { display: flex; gap: 14px; flex-wrap: wrap; }
  .f { flex: 1; min-width: 170px; padding: 14px; border-radius: 12px; color: white; }
  .f b { font-size: 30px; display: block; }
  .paint { background: #e67e22; } .note { background: #2980b9; } .calc { background: #8e44ad; }
  .step { background: white; border-left: 8px solid #27ae60; border-radius: 8px; padding: 12px 16px; margin: 10px 0; box-shadow: 0 1px 3px #0002; }
  .step.pdfs { border-color: #c0392b; } .step.word { border-color: #2c5fb3; }
  .m { display: inline-block; background: #eef2f7; border: 1px solid #c8d0dc; border-radius: 6px; padding: 2px 9px; margin: 2px; font-weight: 600; }
  .ar { color: #999; margin: 0 4px; }
  .lists { display: flex; gap: 14px; flex-wrap: wrap; }
  .l { flex: 1; min-width: 210px; background: white; border-radius: 12px; padding: 12px 16px; border-top: 8px solid; box-shadow: 0 1px 3px #0002; }
  .l h3 { margin: 4px 0 8px; }
  .l1 { border-color: #e67e22; } .l2 { border-color: #27ae60; } .l3 { border-color: #8e44ad; } .l4 { border-color: #16a085; }
  .l ul, .l ol { margin: 6px 0; padding-left: 26px; }
  .key { display: inline-block; background: #333; color: white; border-radius: 6px; padding: 2px 10px; font-family: Consolas, monospace; }
  .btn { display: inline-block; border: 1px solid #999; border-radius: 4px; padding: 0 7px; background: #fff; font-family: Consolas, monospace; }
  .box { background: #fff7d6; border: 2px dashed #e1b12c; border-radius: 12px; padding: 12px 16px; margin-top: 10px; }
  .task { background: white; border-radius: 12px; padding: 8px 18px; border: 3px solid #c0392b; }
  .task label { display: block; padding: 7px 4px; border-bottom: 1px solid #eee; cursor: pointer; }
  .task label:last-child { border: none; }
  .task input { width: 22px; height: 22px; vertical-align: middle; margin-right: 10px; }
  .task input:checked + span { color: #27ae60; text-decoration: line-through; }
  .n { display: inline-block; width: 30px; height: 30px; line-height: 30px; text-align: center; border-radius: 50%; background: #c0392b; color: white; font-weight: 700; margin-right: 8px; }
  .t { border-bottom: 1px solid #eee; padding: 4px 0 8px; }
  .t:last-child { border: none; }
  .task label { border: none !important; }
  details { margin: 0 0 0 52px; }
  summary { color: #2980b9; cursor: pointer; font-weight: 600; font-size: 17px; }
  details ol { background: #eef6fc; border-radius: 8px; padding: 10px 10px 10px 34px; margin: 6px 0; }
  details li { margin: 5px 0; }
  .end { background: #27ae60; color: white; border-radius: 12px; padding: 14px 18px; margin-top: 18px; font-size: 21px; }
</style>
</head>
<body>
<h1>Zadanie: Gazetka klasowa</h1>
<p>Pracujesz sam. Zrób zadania po kolei. Kliknij <b>Jak to zrobić?</b>, gdy nie wiesz. Gotowe zadanie odhacz ✔.</p>
<div class="task">
  <div class="t"><label><input type="checkbox"><span><i class="n">1</i>Na pulpicie utwórz folder <b>Gazetka</b>.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li>Kliknij <b>prawym</b> przyciskiem myszy na pustym miejscu pulpitu.</li><li>Wybierz <span class="m">Nowy</span><span class="ar">▶</span><span class="m">Folder</span>.</li><li>Wpisz nazwę <b>Gazetka</b> i naciśnij <span class="key">Enter</span>.</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">2</i>W programie <b>Paint</b> narysuj logo gazetki. Zapisz je w folderze Gazetka jako <b>logo</b>.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li>Otwórz <span class="m">Start</span> i wpisz <b>Paint</b>. Kliknij Paint.</li><li>Narysuj logo: nazwę gazetki i obrazek. Użyj kolorów!</li><li><span class="m">Plik</span><span class="ar">▶</span><span class="m">Zapisz jako</span>.</li><li>Po lewej kliknij <b>Pulpit</b>, potem dwa razy folder <b>Gazetka</b>.</li><li>Nazwa pliku: <b>logo</b>. Kliknij <span class="m">Zapisz</span>.</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">3</i>Przeczytaj <b>list od wychowawczyni</b> (Skrzynka redakcji). W <b>Notatniku</b> napisz ogłoszenie: dokąd i kiedy jedzie klasa. Zapisz w folderze Gazetka jako <b>ogłoszenie</b>.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li>Otwórz folder <b>Skrzynka redakcji</b> na pulpicie i kliknij dwa razy <b>list od wychowawczyni</b>.</li><li>Znajdź w liście: <b>dokąd</b> jedzie klasa i <b>kiedy</b>.</li><li>Otwórz <span class="m">Start</span>, wpisz <b>Notatnik</b>.</li><li>Napisz 2–3 zdania ogłoszenia, np. <i>Klasa jedzie do … w dniu …</i></li><li><span class="m">Plik</span><span class="ar">▶</span><span class="m">Zapisz jako</span>, wybierz <b>Pulpit</b>, potem <b>Gazetka</b>, nazwa <b>ogłoszenie</b>, <span class="m">Zapisz</span>.</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">4</i>Policz <b>Kalkulatorem</b>, ile kosztuje cała wycieczka. Wynik wpisz do pliku <b>koszt</b> w folderze Gazetka.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li>W liście od wychowawczyni znajdź: ile osób jedzie, ile płaci jedna osoba i ile kosztuje autobus.</li><li>Otwórz <span class="m">Start</span>, wpisz <b>Kalkulator</b>.</li><li>Policz: liczba osób × cena za osobę, potem + autobus.</li><li>W Notatniku wpisz wynik i zapisz w folderze <b>Gazetka</b> jako <b>koszt</b>.</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">5</i>W folderze Gazetka utwórz folder <b>Zdjęcia</b>. Przenieś do niego wszystkie obrazki ze Skrzynki redakcji.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li>Otwórz folder <b>Gazetka</b>.</li><li>Prawy przycisk w środku folderu, <span class="m">Nowy</span><span class="ar">▶</span><span class="m">Folder</span>, nazwa <b>Zdjęcia</b>.</li><li>Otwórz <b>Skrzynkę redakcji</b>. Obrazki to pliki ze zdjęciem albo rysunkiem.</li><li>Przeciągnij każdy obrazek myszką na folder <b>Zdjęcia</b>. Wszystkie 3!</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">6</i>Zdjęcie <b>IMG_0815</b>: zmień nazwę na to, co na nim widać.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li>Kliknij dwa razy zdjęcie <b>IMG_0815</b> i zobacz, co na nim jest. Zamknij je.</li><li>Kliknij zdjęcie raz i naciśnij <span class="key">F2</span>.</li><li>Wpisz nową nazwę: jednym słowem, co widać na zdjęciu. Naciśnij <span class="key">Enter</span>.</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">7</i>Usuń <b>2 reklamy</b> ze Skrzynki redakcji. Nic innego nie usuwaj!</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li>W <b>Skrzynce redakcji</b> znajdź 2 pliki, które w nazwie mają <b>reklama</b>.</li><li>Kliknij plik raz i naciśnij <span class="key">Delete</span>. To samo z drugim.</li><li><b>Uwaga:</b> list, kolęda i wywiad zostają!</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">8</i>Na pulpicie utwórz <b>skrót do Kalkulatora</b>.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li>Prawy przycisk na pustym miejscu pulpitu, <span class="m">Nowy</span><span class="ar">▶</span><span class="m">Skrót</span>.</li><li>W okienku wpisz <b>calc</b> i kliknij <span class="m">Dalej</span>.</li><li>Nazwa: <b>Kalkulator</b>. Kliknij <span class="m">Zakończ</span>.</li><li>Sprawdź: kliknij skrót dwa razy, otworzy się Kalkulator.</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">9</i>Odpowiedz na pytania w pliku <b>quiz</b> na pulpicie.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li>Kliknij dwa razy plik <b>quiz</b> na pulpicie.</li><li>Przy każdym pytaniu wpisz literę <b>A</b>, <b>B</b> albo <b>C</b> po słowie <b>Odpowiedź:</b></li><li>Zapisz: <span class="key">Ctrl</span> + <span class="key">S</span>.</li></ol></details></div>
</div>

<div class="end">Wszystko zrobione? Sprawdź jeszcze raz każdy punkt. Zamknij Paint i Notatnik (zapisane!). Brawo! 🎉</div>

<h1 style="margin-top:40px">Ściąga</h1>

<h2>Programy</h2>
<div class="row">
  <div class="f paint"><b>Paint</b>rysowanie</div>
  <div class="f note"><b>Notatnik</b>tekst</div>
  <div class="f calc"><b>Kalkulator</b>liczenie</div>
</div>

<h2>Zapisywanie</h2>
<div class="step">Zapisz w folderze: <span class="m">Plik</span><span class="ar">▶</span><span class="m">Zapisz jako</span><span class="ar">▶</span><span class="m">Pulpit</span><span class="ar">▶</span><span class="m">Gazetka</span><span class="ar">▶</span>nazwa<span class="ar">▶</span><span class="m">Zapisz</span></div>

<h2>Foldery i pliki</h2>
<div class="lists">
  <div class="l l1"><h3>Nowy folder</h3>prawy przycisk myszy<br><span class="m">Nowy</span><span class="ar">▶</span><span class="m">Folder</span></div>
  <div class="l l2"><h3>Zmień nazwę</h3>kliknij plik, naciśnij <span class="key">F2</span></div>
  <div class="l l3"><h3>Przenieś</h3>przeciągnij plik myszką do folderu</div>
  <div class="l l4"><h3>Usuń</h3>kliknij plik, naciśnij <span class="key">Delete</span></div>
</div>

<h2>Skrót</h2>
<div class="box">Prawy przycisk na pulpicie: <span class="m">Nowy</span><span class="ar">▶</span><span class="m">Skrót</span><span class="ar">▶</span>wpisz <b>calc</b><span class="ar">▶</span><span class="m">Dalej</span><span class="ar">▶</span><span class="m">Zakończ</span></div>
</body>
</html>
'@, (New-Object Text.UTF8Encoding $true))
$msg = 'gotowe: ZADANIE - gazetka.html'
$edge = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if ($edge) {
  $grp = (New-Object Security.Principal.SecurityIdentifier 'S-1-5-32-545').Translate([Security.Principal.NTAccount]).Value
  $tn = 'labctl-gazetka-zadanie'
  $ac = New-ScheduledTaskAction -Execute $edge -Argument "`"$sheet`""
  Register-ScheduledTask -TaskName $tn -Principal (New-ScheduledTaskPrincipal -GroupId $grp -RunLevel Limited) -Action $ac -Force | Out-Null
  Start-ScheduledTask -TaskName $tn
  Start-Sleep -Seconds 3
  & schtasks.exe /delete /tn $tn /f 2>&1 | Out-Null
  $msg += ', otwarta w Edge'
}
Write-Output $msg
