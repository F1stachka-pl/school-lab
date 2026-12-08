# 6 класс: Obóz

Тема: «Формати текстових документів. Списки в текстових документах».

Ученики берут простой текст `plan obozu.txt`, открывают его в LibreOffice Writer и делают 4 вида списков. Потом сохраняют документ в трёх форматах: ODT, DOCX и PDF. Ещё нужно угадать формат файла без расширения и ответить на тест из 5 вопросов. Интернет не нужен.

## Кнопки

1. **Prepare**: у каждого на рабочем столе появятся папка `Materiały - obóz` (`plan obozu.txt`, `zagadka`), файл `ZADANIE - obóz.txt` и файл `quiz - formaty.txt`.
2. **Check**: в любой момент. Внизу будет `wynik: X/9 | quiz: Y/5 | brak: ... | uwagi: ...`.
3. **Clean Up…**: в конце. Закрывает LibreOffice у ученика. Сначала Check.

## Задания и ответы

1. Создать на рабочем столе папку `Obóz`.
2. Открыть `plan obozu.txt` в Writer и сохранить в `Obóz` как ODT («Zapisz jako», тип «Dokument tekstowy ODF (.odt)»).
3. «Co zabrać»: 6 строк сделать **маркированным** списком (кнопка с точками).
4. «Plan dnia»: 6 строк сделать **нумерованным** списком 1, 2, 3.
5. «Zasady»: 3 строки сделать нумерованным списком с **буквами** a, b, c.
6. «Grupy»: **многоуровневый** список. `Wilki` и `Sowy` на первом уровне, имена детей на втором (Tab в начале пункта списка).
7. Сохранить ещё раз как Word (`.docx`). На вопрос Writer «Użyć formatu Word?» ответить «Użyj formatu Word».
8. Экспортировать в PDF: «Plik → Eksportuj jako → Eksportuj jako PDF» или кнопка PDF.
9. `zagadka`: открыть в Notatniku, в начале видно `%PDF`. Переименовать в `zagadka.pdf`. Если расширения скрыты, сначала включить «Widok → Rozszerzenia nazw plików».
10. Тест.

**Ответы quiz:** 1 A, 2 B, 3 C, 4 A, 5 B.

## Что Check прощает

Check засчитывает пункт и пишет пометку в `uwagi`:

- Формат определяется по содержимому файла, а не по имени. Файл сохранён в «Dokumenty» или на рабочем столе, имя «Bez nazwy 1».
- Списки, набранные вручную (`- śpiwór`, `1. Pobudka`, `a) Słuchamy…`). Пометка `lista wpisana ręcznie`.
- Многоуровневый список, сделанный отступом (Tab) вместо второго уровня. Пометка `wcięcie zamiast listy wielopoziomowej`.
- Список только в DOCX, без ODT: списки засчитываются, а пункт 2 нет.
- Ответы маленькими буквами, кириллицей, словом (`TXT`, `punktowana`), одной строкой (`1A 2B 3C`).

Не засчитывается: маркированный список вместо нумерованного (и наоборот), цифры вместо букв в «Zasady», все группы и имена на одном уровне, `zagadka` с другим расширением. Что именно было не так, видно в `uwagi`.

## Самотест

Lessons → **Self-Tests** → **Test Obóz…**, только на тестовом ПК. Последняя строка: `test oboz: 8/8 ok`.

## Повторить в начале (5 мин)

- Формат = как хранится документ. TXT: только текст. ODT: Writer. DOCX: Word. PDF: для чтения и печати, выглядит одинаково везде.
- Расширение: часть имени после точки. По нему Windows выбирает программу.
- Три вида списков: маркированный, нумерованный, многоуровневый.

## На доске

```board
OBÓZ

Formaty:   .txt  sam tekst      .odt  Writer      .docx  Word      .pdf  do druku

Zapisz jako ODT:    Plik → Zapisz jako → Typ: Dokument tekstowy ODF (.odt)
Zapisz jako DOCX:   Plik → Zapisz jako → Typ: Word 2007–365 (.docx) → Użyj formatu Word
PDF:                Plik → Eksportuj jako → Eksportuj jako PDF

Lista punktowana:   zaznacz wiersze → przycisk z kropkami
Lista numerowana:   zaznacz wiersze → przycisk 1, 2, 3
Litery a, b, c:     Format → Wypunktowania i numeracja → a, b, c
Poziom niżej:       Tab na początku punktu      poziom wyżej: Shift+Tab

Rozszerzenia:       w folderze: Widok → Rozszerzenia nazw plików
```
