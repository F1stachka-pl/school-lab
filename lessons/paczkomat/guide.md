# 8 класс: Paczkomat

Тема: «Операції з архівами» + ПР №2 «Операції з архівами даних». Продолжение урока Archives. Интернет не нужен.

## Перед уроком

На ПК нужен **7-Zip**. Он уже добавлен в панель: Setup → Programs → **7-Zip** → **Send**. Ставится тихо на все включённые ПК, ход виден во вкладке Activity. Если 7-Zip нет, Prepare и Check ответят `brak 7-Zip na tym komputerze`.

## Кнопки

1. **Prepare**: у каждого на рабочем столе появятся папка `Paczkomat` и файл `ZADANIE - paczkomat.txt`.
2. **Check**: в любой момент, внизу `wynik: X/10 | zadania .../6, odpowiedzi .../4 | brak: ... | bonus ukryte nazwy: TAK/nie`.
3. **Clean Up…**: в конце. Сначала Check, потому что результаты нигде не сохраняются.

## Задания и ответы

1. Вынуть из `magazyn.zip` только `paczka-137.txt` (она в папке `Gdańsk`). Открыть архив двойным щелчком, перетащить один файл наружу. Если распаковано больше 5 посылок, пункт не засчитывается.
2. Добавить `etykieta.txt` в `zwrot.zip`: перетащить файл в открытый архив (Проводник или 7-Zip).
3. Удалить `DARMOWE_DOLADOWANIE.exe` из `od nieznajomego.zip`: открыть архив, выделить файл, Delete. Остальные 2 файла должны остаться. Файл безопасный: внутри только текст.
4. Папка `Dla babci`: 3 фото, каждое больше 1 МБ. ZIP их почти не сжимает. 7-Zip → «Dodaj do archiwum…» → «Podziel na woluminy, bajtów»: вписать `1M`. Получатся файлы `.001`, `.002`, … Проверка: все части не больше 1 МБ, внутри все 3 фото.
5. Папка `Dane klienta` с паролем `Kurier2026`: 7-Zip → «Dodaj do archiwum…» → «Szyfrowanie», пароль два раза. Формат 7z или zip, оба засчитываются. **Бонус**: формат 7z и галочка «Szyfruj nazwy plików», тогда без пароля не видно даже имён файлов.
6. Папка `Przepis` в самораспаковывающийся архив: «Dodaj do archiwum…» → формат 7z → галочка «Utwórz archiwum SFX». Получится `Przepis.exe`.
7. `skrytka-17.7z`: пароль = код из `SMS.txt`: **583921**. Внутри `nagroda.txt`, ответ на вопрос 3: **KOMETA**. Проводник такой архив не откроет, нужен 7-Zip.
8. `archiwum klienta.zip`: 7-Zip → «Testuj archiwum». Ошибка CRC в **cennik.txt** (ответ на вопрос 4).

Ответы части 2:
1. До Вроцлава: **13** посылок.
2. Самая большая посылка: **158** (папка `Poznań`, столбец «Rozmiar»).
3. **KOMETA**.
4. **cennik.txt**.

## Показать в начале (5 мин)

- Архив можно открыть как папку и работать внутри: вынуть один файл, добавить, удалить. Распаковывать всё не нужно.
- Меню 7-Zip: правый щелчок по файлу или папке → 7-Zip. В Windows 11 сначала «Pokaż więcej opcji».
- Пароль на архив: 7-Zip умеет, Проводник Windows не умеет.

## Обсудить в конце

- Почему фото не сжались: JPG уже сжат, поэтому помогает только деление на части.
- Зачем шифровать имена: имя `hasła do banku.txt` само выдаёт секрет.
- SFX удобен для получателя без архиватора. Но `.exe` от незнакомого человека запускать нельзя: это задание 3.

## На доске

```board
7-Zip: prawy przycisk → 7-Zip (Windows 11: najpierw „Pokaż więcej opcji”)

Otwórz archiwum:        dwa kliknięcia
Wyjmij jeden plik:      przeciągnij go z archiwum do folderu
Dodaj plik:             przeciągnij go do otwartego archiwum
Usuń z archiwum:        zaznacz plik w archiwum → Delete

7-Zip → Dodaj do archiwum…
  Części po 1 MB:       Podziel na woluminy → 1M
  Hasło:                Szyfrowanie → hasło 2 razy
  Ukryj nazwy plików:   format 7z + Szyfruj nazwy plików
  Samorozpakowujące:    format 7z + Utwórz archiwum SFX

Sprawdź archiwum:       7-Zip → Testuj archiwum
```
