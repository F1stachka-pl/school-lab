# 11 класс: Witryna

Тема 2 «Проектування та верстка веб-сторінок», уроки 6–8: гіпертекстовий документ, гіперпосилання, таблиці та списки. Основы разметки класс уже знает (урок First Web Page), поэтому теорию не повторяем: сразу практика. Новое здесь: сайт из нескольких страниц, меню, таблица, нумерованный список, якоря, `target`, `mailto:`, общий файл CSS. Интернет не нужен (ссылка на Википедию проверяется только в коде).

## Перед уроком

Нужен **VS Code** на ПК: Setup → Programs → Visual Studio Code → Send. Если его нет, Prepare напишет `uwaga: brak VS Code`.

## Кнопки

1. **Prepare**: на рабочем столе папка `Witryna` и файл `ZADANIE - witryna.txt`. Если ученик вошёл, папка сразу откроется в VS Code с `dane.txt`, а `ściąga.html` в Edge. В папке: `dane.txt` (все тексты и план поездки), `ściąga.html` (скелет сайта: список файлов и шаблон страницы с `<link>` и меню; новые теги: ссылки, якоря, таблица, `<ol>`, общий CSS), `wawel.jpg`, `rynek.jpg`, `smok.jpg` (1200×800), пустые `index.html`, `plan.html`, `kontakt.html`, `styl.css`.
2. **Check**: в любой момент, внизу `wynik: X/10 | brak: ...`.
3. **Update Cheat Sheet**: заново пишет только `ściąga.html`. Страницы учеников не трогает. Нужна, если шпаргалку поменяли во время урока.
4. **Clean Up…**: в конце. Сначала Check, потому что сайты учеников нигде не сохраняются.

## Что проверяет Check (10 пунктов)

1. `3 strony, różne title`: у всех трёх страниц есть `<title>`, не «Document», все разные.
2. `menu na każdej stronie`: на каждой странице есть ссылки на две другие.
3. `tabela z th`: в `plan.html` есть `<table>`, `<th>` и не меньше 5 строк `<tr>`.
4. `ol (3× li)`: на любой странице `<ol>` с 3+ пунктами.
5. `nowa karta`: ссылка с `target="_blank"`.
6. `mailto`: в `kontakt.html` ссылка `href="mailto:wycieczka@klasa.lab"`.
7. `kotwice (3 dni)`: в `plan.html` минимум 3 ссылки `#…`, и для каждой есть элемент с таким `id` на той же странице.
8. `zdjęcie-link`: `<img>` внутри `<a href="….jpg">`.
9. `styl.css na 3 stronach`: `styl.css` не пустой и подключён `<link>` на всех трёх страницах.
10. `ramki tabeli w CSS`: в `styl.css` у `table`, `th` или `td` есть `border:` (`border-collapse` не считается).

## Пример решения пунктов 7 и 8

```html
<a href="#dzien1">Dzień 1</a> <a href="#dzien2">Dzień 2</a> <a href="#dzien3">Dzień 3</a>
...
<tr id="dzien1"><td>Dzień 1</td><td>7:00</td> ...

<a href="wawel.jpg"><img src="wawel.jpg" alt="Wawel" width="300"></a>
```

## Показать в начале (5 мин)

- Сайт = несколько файлов `.html` в одной папке, связанных ссылками. Ссылка на свой файл: просто имя, `href="plan.html"`.
- Меню одинаковое на всех страницах: написать один раз и скопировать.
- Один `styl.css` на все страницы: поменял цвет в одном месте, поменялось везде.

## Обсудить в конце

- Чем ссылка на файл (`plan.html`) отличается от ссылки на сайт (`https://…`).
- Почему CSS лучше держать в отдельном файле, а не в `<style>` на каждой странице.
- `target="_blank"`: когда удобно, а когда раздражает.

## На доске

```board
WITRYNA: kilka stron połączonych linkami

Link do swojej strony:     <a href="plan.html">Plan</a>
Nowa karta:                <a href="https://..." target="_blank">...</a>
Nowy e-mail:               <a href="mailto:adres@...">...</a>
Kotwica:                   <a href="#dzien1">Dzień 1</a>   ...   <tr id="dzien1">
Zdjęcie-link:              <a href="wawel.jpg"><img src="wawel.jpg" alt="..."></a>

Tabela:
<table>
  <tr> <th>Dzień</th> <th>Godzina</th> </tr>
  <tr> <td>Dzień 1</td> <td>7:00</td> </tr>
</table>

Lista numerowana:          <ol> <li>...</li> </ol>

Wspólny CSS (w <head>):    <link rel="stylesheet" href="styl.css">
Ramki:                     table, th, td { border: 1px solid black; }
```
