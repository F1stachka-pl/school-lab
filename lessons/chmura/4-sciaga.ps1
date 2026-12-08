# Krok 4: kładzie na pulpit ucznia „ZADANIE - chmura.html”: zadanie z polami do odhaczenia,
# przyciskami „Jak to zrobić?” i kolorową ściągą (chmura, udostępnianie, tłumacz).
# Cicho: niczego nie otwiera i nie zamyka, Edge z chmurą zostaje bez zmian. Clean Up też ją usuwa.
#HEAD
if (-not (Test-Path -LiteralPath $mat)) { Write-Output 'brak folderu „Materiały - chmura”: najpierw Prepare'; return }
$sheet = Join-Path $desk 'ZADANIE - chmura.html'
$html = @'
<!DOCTYPE html>
<html lang="pl">
<head>
<meta charset="utf-8">
<title>Zadanie: Chmura klasy</title>
<style>
  body { font-family: Segoe UI, sans-serif; max-width: 1000px; margin: 24px auto; padding: 0 20px; color: #222; background: #fafaf7; font-size: 19px; }
  h1 { color: #1e6fd9; margin-bottom: 6px; }
  h2 { margin-top: 30px; border-bottom: 3px solid #ddd; padding-bottom: 4px; }
  .row { display: flex; gap: 14px; flex-wrap: wrap; }
  .f { flex: 1; min-width: 170px; padding: 14px; border-radius: 12px; color: white; }
  .f b { font-size: 24px; display: block; margin-bottom: 4px; }
  .v1 { background: #7f8c8d; } .v2 { background: #e67e22; } .v3 { background: #27ae60; } .v4 { background: #2980b9; }
  .step { background: white; border-left: 8px solid #1e6fd9; border-radius: 8px; padding: 12px 16px; margin: 10px 0; box-shadow: 0 1px 3px #0002; }
  .m { display: inline-block; background: #eef2f7; border: 1px solid #c8d0dc; border-radius: 6px; padding: 2px 9px; margin: 2px; font-weight: 600; }
  .ar { color: #999; margin: 0 4px; }
  .key { display: inline-block; background: #333; color: white; border-radius: 6px; padding: 2px 10px; font-family: Consolas, monospace; }
  .box { background: #fff7d6; border: 2px dashed #e1b12c; border-radius: 12px; padding: 12px 16px; margin-top: 10px; }
  .task { background: white; border-radius: 12px; padding: 8px 18px; border: 3px solid #1e6fd9; }
  .task label { display: block; padding: 7px 4px; cursor: pointer; }
  .task input { width: 22px; height: 22px; vertical-align: middle; margin-right: 10px; }
  .task input:checked + span { color: #27ae60; text-decoration: line-through; }
  .n { display: inline-block; width: 30px; height: 30px; line-height: 30px; text-align: center; border-radius: 50%; background: #1e6fd9; color: white; font-weight: 700; margin-right: 8px; font-style: normal; }
  .t { border-bottom: 1px solid #eee; padding: 4px 0 8px; }
  .t:last-child { border: none; }
  details { margin: 0 0 0 52px; }
  summary { color: #2980b9; cursor: pointer; font-weight: 600; font-size: 17px; }
  details ol { background: #eef6fc; border-radius: 8px; padding: 10px 10px 10px 34px; margin: 6px 0; }
  details li { margin: 5px 0; }
</style>
</head>
<body>
<h1>Zadanie: Chmura klasy</h1>
<p>Adres chmury: <b>__CLOUD__</b> (jest też w pliku <b>ZADANIE - chmura.txt</b>).</p>
<p>Zrób zadania po kolei. Kliknij <b>Jak to zrobić?</b>, gdy nie wiesz. Gotowe zadanie odhacz ✔.</p>
<div class="task">
  <div class="t"><label><input type="checkbox"><span><i class="n">1</i>Zaloguj się do Chmury klasy.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li>Chmura jest otwarta w <b>Edge</b>. Jeśli nie: otwórz Edge i wpisz adres z góry tej strony.</li><li>Wpisz swoje <b>imię i nazwisko</b>, kliknij <span class="m">Dalej</span>.</li><li>Pomyliłeś się w nazwisku? Kliknij <span class="m">Wyloguj</span> i wpisz jeszcze raz.</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">2</i>Utwórz folder <b>Projekt</b>.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li>Po lewej kliknij <span class="m">💾 Mój dysk</span>.</li><li>Kliknij <span class="m">＋ Nowy</span><span class="ar">▶</span><span class="m">📁 Nowy folder</span>.</li><li>Wpisz nazwę <b>Projekt</b> i zatwierdź.</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">3</i>Wgraj do folderu Projekt zdjęcie z folderu <b>Materiały - chmura</b>.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li>Kliknij dwa razy folder <b>Projekt</b>, żeby do niego wejść.</li><li><span class="m">＋ Nowy</span><span class="ar">▶</span><span class="m">⬆ Wgraj plik</span>.</li><li>Po lewej <b>Pulpit</b>, potem folder <b>Materiały - chmura</b>, zdjęcie <b>zdjęcie - wycieczka</b>, <span class="m">Otwórz</span>.</li><li>Zdjęcie jest w złym folderze? Przy zdjęciu kliknij <span class="m">Przenieś</span> i wybierz <b>Projekt</b>.</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">4</i>W folderze Projekt utwórz dokument <b>Tłumaczenia</b>.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li>Wejdź do folderu <b>Projekt</b>.</li><li><span class="m">＋ Nowy</span><span class="ar">▶</span><span class="m">📄 Nowy dokument</span>.</li><li>Zamiast „Dokument bez tytułu” wpisz <b>Tłumaczenia</b>.</li><li>Zła nazwa? Kliknij <span class="m">Zmień nazwę</span>.</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">5</i>Przetłumacz teksty 1, 2 i 3 z dokumentu <b>Teksty do tłumaczenia</b> i wklej tłumaczenia do dokumentu Tłumaczenia.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li>Po lewej <span class="m">👥 Udostępnione dla mnie</span>, otwórz <b>Teksty do tłumaczenia</b>.</li><li>Zaznacz myszką tekst 1 i skopiuj: <span class="key">Ctrl</span> + <span class="key">C</span>.</li><li>Nowa karta: <span class="key">Ctrl</span> + <span class="key">T</span>. Wpisz <b>translate.google.com</b>.</li><li>Wybierz języki: z jakiego i na jaki. Wklej tekst po lewej: <span class="key">Ctrl</span> + <span class="key">V</span>.</li><li>Skopiuj tłumaczenie z prawej strony.</li><li>Wróć do karty z chmurą, otwórz <b>Tłumaczenia</b> (Mój dysk ▶ Projekt) i wklej.</li><li>To samo dla tekstów 2 i 3. Dokument zapisuje się sam.</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">6</i>Udostępnij dokument Tłumaczenia koledze lub koleżance.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li>W folderze <b>Projekt</b>, przy dokumencie <b>Tłumaczenia</b>, kliknij <span class="m">Udostępnij</span>.</li><li>Znajdź kolegę: wpisz jego imię w polu „Szukaj osoby…”.</li><li>Obok imienia wybierz <span class="m">Może wyświetlać</span>, <span class="m">Może komentować</span> albo <span class="m">Może edytować</span>.</li><li>Kliknij <span class="m">Gotowe</span>.</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">7</i>W dokumencie <b>Ankieta klasy</b> dodaj komentarz: Twój ulubiony przedmiot.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li><span class="m">👥 Udostępnione dla mnie</span>, otwórz <b>Ankieta klasy</b>.</li><li>Kliknij <span class="m">Komentarze</span>.</li><li>Wpisz odpowiedź w polu „Dodaj komentarz…” i kliknij <span class="m">Dodaj</span>.</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">8</i>Ktoś zepsuł Twój dokument <b>Wiersz</b>. Przywróć jego poprzednią wersję.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li><span class="m">💾 Mój dysk</span>, otwórz <b>Wiersz</b>.</li><li>Kliknij <span class="m">Historia wersji</span>.</li><li>Klikaj starsze wersje po prawej i czytaj. Znajdź wersję, w której wiersz jest dobry.</li><li>Kliknij <span class="m">Przywróć tę wersję</span>.</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">9</i>Twoje <b>Wypracowanie</b> jest w koszu. Przywróć je.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li>Po lewej kliknij <span class="m">🗑 Kosz</span>.</li><li>Przy <b>Wypracowanie</b> kliknij <span class="m">Przywróć</span>. <b>Nie</b> klikaj „Usuń na zawsze”!</li><li>Sprawdź: Wypracowanie jest znowu w <span class="m">💾 Mój dysk</span>.</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">10</i>Pobierz na komputer plik <b>Plakat - dzień otwarty</b>.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li><span class="m">👥 Udostępnione dla mnie</span>.</li><li>Przy <b>Plakat - dzień otwarty</b> kliknij <span class="m">Pobierz</span>.</li><li>Plik jest w folderze <b>Pobrane</b> na komputerze.</li></ol></details></div>
  <div class="t"><label><input type="checkbox"><span><i class="n">11</i>Rozwiąż <b>Quiz</b> w chmurze.</span></label>
    <details><summary>Jak to zrobić?</summary><ol><li>Po lewej kliknij <span class="m">✎ Quiz</span>.</li><li>Przy każdym pytaniu zaznacz jedną odpowiedź.</li><li>Kliknij <span class="m">Wyślij odpowiedzi</span>. Uwaga: wysłać można <b>tylko raz</b>. Najpierw sprawdź wszystkie pytania!</li></ol></details></div>
</div>

<h1 style="margin-top:40px">Ściąga: chmura</h1>

<h2>Gdzie co jest</h2>
<div class="row">
  <div class="f v4"><b>💾 Mój dysk</b>Twoje pliki i foldery</div>
  <div class="f v3"><b>👥 Udostępnione dla mnie</b>pliki, które dali Ci inni</div>
  <div class="f v1"><b>🗑 Kosz</b>usunięte pliki: można je przywrócić</div>
  <div class="f v2"><b>✎ Quiz</b>pytania, wysyłasz raz</div>
</div>

<h2>Przyciski</h2>
<div class="step">Nowy folder / dokument / wgraj plik: <span class="m">＋ Nowy</span></div>
<div class="step">Przenieś do folderu: <span class="m">Przenieś</span><span class="ar">▶</span>wybierz folder</div>
<div class="step">Udostępnij: <span class="m">Udostępnij</span><span class="ar">▶</span>osoba<span class="ar">▶</span>prawo<span class="ar">▶</span><span class="m">Gotowe</span></div>
<div class="step">Komentarz: otwórz dokument<span class="ar">▶</span><span class="m">Komentarze</span><span class="ar">▶</span><span class="m">Dodaj</span></div>
<div class="step">Stara wersja: otwórz dokument<span class="ar">▶</span><span class="m">Historia wersji</span><span class="ar">▶</span><span class="m">Przywróć tę wersję</span></div>
<div class="step">Z kosza: <span class="m">🗑 Kosz</span><span class="ar">▶</span><span class="m">Przywróć</span></div>

<h2>Prawa przy udostępnianiu</h2>
<div class="row">
  <div class="f v1"><b>Może wyświetlać</b>tylko czyta</div>
  <div class="f v2"><b>Może komentować</b>czyta i pisze komentarze</div>
  <div class="f v3"><b>Może edytować</b>może zmieniać dokument</div>
</div>

<h2>Tłumacz online</h2>
<div class="step"><b>translate.google.com</b> albo <b>deepl.com</b>. Wybierz język po lewej i po prawej.</div>
<div class="step">Kopiuj <span class="key">Ctrl</span>+<span class="key">C</span> &nbsp; Wklej <span class="key">Ctrl</span>+<span class="key">V</span> &nbsp; Nowa karta <span class="key">Ctrl</span>+<span class="key">T</span> &nbsp; Inna karta <span class="key">Ctrl</span>+<span class="key">Tab</span></div>
<div class="box">Tłumacz czasem się myli, zwłaszcza w przysłowiach. Przeczytaj tłumaczenie, zanim je wkleisz. Nie wpisuj do tłumacza haseł ani danych osobowych.</div>
</body>
</html>
'@
[IO.File]::WriteAllText($sheet, $html.Replace('__CLOUD__', $cloud), (New-Object Text.UTF8Encoding $true))
Write-Output 'gotowe: ZADANIE - chmura.html na pulpicie (nie otwierana)'
