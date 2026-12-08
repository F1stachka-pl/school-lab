# Krok 4: kładzie na pulpit ucznia „ZADANIE - obóz.html”: zadanie z polami do odhaczenia i kolorową
# ściągę (formaty, zapisywanie, listy)
# i otwiera ją w Edge w sesji ucznia. Prace ucznia zostają bez zmian. Clean Up też ją usuwa.
#HEAD
if (-not (Test-Path -LiteralPath $mat)) { Write-Output 'brak folderu „Materiały - obóz”: najpierw Prepare'; return }
$sheet = Join-Path $desk 'ZADANIE - obóz.html'
[IO.File]::WriteAllText($sheet, @'
<!DOCTYPE html>
<html lang="pl">
<head>
<meta charset="utf-8">
<title>Zadanie: Obóz</title>
<style>
  body { font-family: Segoe UI, sans-serif; max-width: 1000px; margin: 24px auto; padding: 0 20px; color: #222; background: #fafaf7; font-size: 19px; }
  h1 { color: #c0392b; margin-bottom: 6px; }
  h2 { margin-top: 30px; border-bottom: 3px solid #ddd; padding-bottom: 4px; }
  .row { display: flex; gap: 14px; flex-wrap: wrap; }
  .f { flex: 1; min-width: 170px; padding: 14px; border-radius: 12px; color: white; }
  .f b { font-size: 30px; display: block; }
  .txt { background: #7f8c8d; } .odt { background: #2980b9; } .docx { background: #2c5fb3; } .pdf { background: #c0392b; }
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
</style>
</head>
<body>
<h1>Zadanie: Obóz</h1>
<p>Zrób zadania po kolei. Kliknij <b>Jak to zrobić?</b>, gdy nie wiesz. Gotowe zadanie odhacz ✔.</p>
<div class="task">
  <div class="t"><label><input type="checkbox"><span><i class="n">1</i>Na pulpicie utwórz folder <b>Obóz</b>.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li>Kliknij <b>prawym</b> przyciskiem myszy na pustym miejscu pulpitu.</li><li>Wybierz <span class="m">Nowy</span><span class="ar">▶</span><span class="m">Folder</span>.</li><li><b>Od razu</b> wpisz nazwę <b>Obóz</b> i naciśnij <span class="key">Enter</span>. Nie zostawiaj nazwy „Nowy folder”!</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">2</i>Plik <b>plan obozu.txt</b> (Materiały - obóz) zapisz w folderze Obóz jako <b>ODT</b>.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li>Plan jest już otwarty w programie <b>Writer</b>. Jeśli nie: prawy przycisk na pliku, <span class="m">Otwórz za pomocą</span><span class="ar">▶</span><span class="m">LibreOffice Writer</span>.</li><li><span class="m">Plik</span><span class="ar">▶</span><span class="m">Zapisz jako</span>.</li><li>Po lewej <b>Pulpit</b>, potem dwa razy folder <b>Obóz</b>.</li><li>Typ pliku: <b>Dokument tekstowy ODF (.odt)</b>. Kliknij <span class="m">Zapisz</span>.</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">3</i>„Co zabrać”: lista <b>punktowana</b>.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li>Zaznacz myszką 6 wierszy pod „Co zabrać” (śpiwór … mapa).</li><li>Kliknij przycisk z <b>kropkami</b> na pasku u góry.</li><li>Przed każdym wierszem jest teraz kropka •.</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">4</i>„Plan dnia”: lista <b>numerowana</b> 1, 2, 3.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li>Zaznacz 6 wierszy pod „Plan dnia” (Pobudka … Cisza nocna).</li><li>Kliknij przycisk z <b>cyframi 1, 2, 3</b>.</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">5</i>„Zasady”: lista z literami <b>a, b, c</b>.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li>Zaznacz 3 wiersze pod „Zasady”. Tylko te 3!</li><li><span class="m">Format</span><span class="ar">▶</span><span class="m">Wypunktowania i numeracja</span>.</li><li>Otwórz zakładkę z numeracją i kliknij wzór <b>a) b) c)</b>. Kliknij <span class="m">OK</span>.</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">6</i>„Grupy”: lista <b>wielopoziomowa</b>: imiona dzieci pod nazwą grupy.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li>Zaznacz 6 wierszy: Wilki, Ania, Bartek, Sowy, Ola, Kuba.</li><li>Kliknij przycisk z <b>cyframi 1, 2, 3</b>.</li><li>Kliknij <b>przed</b> literą A w „Ania”. <b>Nic nie zaznaczaj!</b></li><li>Naciśnij <span class="key">Tab</span>. Ania przesunie się w prawo, poziom niżej.</li><li>To samo dla: Bartek, Ola, Kuba.</li><li>Tekst zniknął? Naciśnij <span class="key">Ctrl</span> + <span class="key">Z</span> i spróbuj jeszcze raz, bez zaznaczania.</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">7</i>Zapisz plan także jako <b>DOCX</b>.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li><span class="m">Plik</span><span class="ar">▶</span><span class="m">Zapisz jako</span>, folder <b>Obóz</b>.</li><li>Typ pliku: <b>Word 2007–365 (.docx)</b>. Kliknij <span class="m">Zapisz</span>.</li><li>Pytanie o format: kliknij <span class="m">Użyj formatu Word</span>.</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">8</i>Zapisz plan także jako <b>PDF</b>.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li><span class="m">Plik</span><span class="ar">▶</span><span class="m">Eksportuj jako</span><span class="ar">▶</span><span class="m">Eksportuj jako PDF</span>.</li><li>Kliknij <span class="m">Eksportuj</span>, wybierz folder <b>Obóz</b>, <span class="m">Zapisz</span>.</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">9</i>Plik <b>zagadka</b> nie ma rozszerzenia. Sprawdź, co to za plik, i dopisz właściwe rozszerzenie.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li>W folderze kliknij <span class="m">Widok</span> i zaznacz ✔ <b>Rozszerzenia nazw plików</b>.</li><li>Prawy przycisk na <b>zagadka</b>, <span class="m">Otwórz za pomocą</span><span class="ar">▶</span><span class="m">Notatnik</span>.</li><li>Popatrz na <b>pierwszą linijkę</b>: jakie 4 litery są na początku? Zamknij Notatnik, nic nie zmieniaj.</li><li>Kliknij <b>zagadka</b> raz, naciśnij <span class="key">F2</span> i dopisz kropkę i rozszerzenie (patrz ściąga na dole).</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">10</i>Odpowiedz na pytania w pliku <b>quiz - formaty</b> na pulpicie.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li>Kliknij dwa razy plik <b>quiz - formaty</b> na pulpicie.</li><li>Po każdym słowie <b>Odpowiedź:</b> wpisz literę A, B albo C.</li><li>Zapisz: <span class="key">Ctrl</span> + <span class="key">S</span>.</li></ol></details></div>
</div>

<h1 style="margin-top:40px">Ściąga: formaty i listy</h1>

<h2>Formaty plików</h2>
<div class="row">
  <div class="f txt"><b>.txt</b>sam tekst, bez kolorów i pogrubienia</div>
  <div class="f odt"><b>.odt</b>LibreOffice Writer</div>
  <div class="f docx"><b>.docx</b>Microsoft Word</div>
  <div class="f pdf"><b>.pdf</b>do czytania i druku, wszędzie wygląda tak samo</div>
</div>

<h2>Zapisywanie</h2>
<div class="step">ODT:
  <span class="m">Plik</span><span class="ar">▶</span><span class="m">Zapisz jako</span><span class="ar">▶</span>Typ: <span class="m">Dokument tekstowy ODF (.odt)</span></div>
<div class="step word">DOCX:
  <span class="m">Plik</span><span class="ar">▶</span><span class="m">Zapisz jako</span><span class="ar">▶</span>Typ: <span class="m">Word 2007–365 (.docx)</span><span class="ar">▶</span><span class="m">Użyj formatu Word</span></div>
<div class="step pdfs">PDF:
  <span class="m">Plik</span><span class="ar">▶</span><span class="m">Eksportuj jako</span><span class="ar">▶</span><span class="m">Eksportuj jako PDF</span></div>

<h2>Listy</h2>
<p>Zaznacz wiersze myszką, potem kliknij przycisk.</p>
<div class="lists">
  <div class="l l1"><h3>Punktowana</h3>przycisk <span class="btn">• ≡</span>
    <ul><li>jabłko</li><li>gruszka</li><li>śliwka</li></ul></div>
  <div class="l l2"><h3>Numerowana</h3>przycisk <span class="btn">1. ≡</span>
    <ol><li>wstajemy</li><li>myjemy zęby</li><li>idziemy</li></ol></div>
  <div class="l l3"><h3>Litery a, b, c</h3><span class="m">Format</span><span class="ar">▶</span><span class="m">Wypunktowania i numeracja</span><span class="ar">▶</span>a, b, c
    <ol type="a"><li>czerwony</li><li>zielony</li><li>niebieski</li></ol></div>
  <div class="l l4"><h3>Wielopoziomowa</h3><span class="key">Tab</span> poziom niżej, <span class="key">Shift</span>+<span class="key">Tab</span> poziom wyżej
    <ol><li>Klasa A<ul><li>Zosia</li><li>Tomek</li></ul></li><li>Klasa B<ul><li>Maja</li></ul></li></ol></div>
</div>

<h2>Jaki to format? (Notatnik, początek pliku)</h2>
<div class="row"><div class="f pdf"><b>%PDF</b>to plik .pdf</div><div class="f docx"><b>PK</b>to .odt albo .docx</div><div class="f txt"><b>zwykły tekst</b>to .txt</div></div>

<h2>Rozszerzenia</h2>
<div class="box">Nie widzisz końcówki <b>.pdf</b>, <b>.txt</b>? W folderze:
  <span class="m">Widok</span><span class="ar">▶</span><span class="m">Rozszerzenia nazw plików</span> ✔</div>
</body>
</html>
'@, (New-Object Text.UTF8Encoding $true))
$msg = 'gotowe: ZADANIE - obóz.html'
$edge = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if ($edge) {
  $grp = (New-Object Security.Principal.SecurityIdentifier 'S-1-5-32-545').Translate([Security.Principal.NTAccount]).Value
  $tn = 'labctl-oboz-sciaga'
  $ac = New-ScheduledTaskAction -Execute $edge -Argument "`"$sheet`""
  Register-ScheduledTask -TaskName $tn -Principal (New-ScheduledTaskPrincipal -GroupId $grp -RunLevel Limited) -Action $ac -Force | Out-Null
  Start-ScheduledTask -TaskName $tn
  Start-Sleep -Seconds 3
  & schtasks.exe /delete /tn $tn /f 2>&1 | Out-Null
  $msg += ', otwarta w Edge'
}
Write-Output $msg
