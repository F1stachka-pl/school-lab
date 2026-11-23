# Panel klasy: instrukcja dla drugiego nauczyciela

Panel działa na Macu (`server.py` i folder `web/`). Na każdym z 21 komputerów z Windows 10 działa agent `labctl` (folder `agent/`).
Każdy z nas uruchamia panel na swoim Macu. Oba Maki muszą mieć **tę samą wersję** z tego repozytorium.

> **Dlaczego ta sama wersja jest ważna:** panel porównuje agenta na PC ze swoim folderem `agent/`. Jeśli Twoja kopia jest starsza,
> Twój panel „zaktualizuje” wszystkie PC do starej wersji. Stary agent nie umie sam znaleźć panelu po zmianie adresu IP Maca.
> **Przed każdym uruchomieniem panelu pobierz aktualizację** (punkt 3).

## 1. Czego nie ma w repozytorium

- **`data/`**: klucz SSH, który daje pełny dostęp do wszystkich PC, token i hasło panelu oraz lista PC.
  Skopiuj ten folder z Maca kolegi przez **AirDrop** albo pendrive. Nigdy nie wrzucaj go do repozytorium ani do internetu.
- **`files/apps/`**: instalatory programów (LibreOffice ma 373 MB). Skopiuj go razem z `data/`.
  Bez niego panel działa, ale przycisk **Send** przy programie nie zadziała.

## 2. Pierwsze pobranie

1. Zainstaluj **GitHub Desktop**: https://desktop.github.com. Zaloguj się kontem GitHub, które dostało zaproszenie do repozytorium.
   Zaproszenie przychodzi mailem: otwórz je i kliknij „Accept invitation”.
2. W GitHub Desktop: **File → Clone repository** → zakładka **GitHub.com** → wybierz `school-lab`.
   W polu **Local path** wybierz Biurko (`Desktop`). Kliknij **Clone**.
3. Do folderu `Desktop/school-lab` skopiuj foldery **`data/`** i **`files/apps/`** od kolegi (punkt 1).
   Jeśli masz już starą kopię panelu, zastąp jej `data/` nowym: stara lista PC ma nieaktualne adresy.
4. Jeśli macOS poprosi o „narzędzia wiersza poleceń” (python3), kliknij **Instaluj** i poczekaj.

## 3. Aktualizacja (przed każdym uruchomieniem)

1. Zamknij panel, jeśli działa.
2. W GitHub Desktop kliknij **Fetch origin**, a potem **Pull origin**, jeśli się pojawi.
3. Uruchom panel ponownie (punkt 4).

Nie zmieniaj plików w folderze, chyba że chcesz wysłać zmianę: wtedy GitHub Desktop pokaże ją w **Changes**.

## 4. Uruchomienie panelu

1. W Finderze otwórz `Desktop/school-lab` i kliknij dwa razy **`start.command`**. Otworzy się okno Terminala: nie zamykaj go, dopóki pracujesz.
   Jeśli macOS zablokuje plik: kliknij go prawym przyciskiem → **Otwórz** → **Otwórz**.
2. Jeśli macOS zapyta „Zezwolić na połączenia przychodzące?”, kliknij **Zezwól**.
3. Otwórz w przeglądarce http://localhost:8765 i zaloguj się hasłem panelu (tym samym co kolega).
4. Po lekcji zamknij okno Terminala: panel się wyłączy.

## 5. Dwa Maki: zasady

- **Nie uruchamiajcie obu paneli jednocześnie.** PC łączą się z tym panelem, który znajdą pierwszy.
  Jeśli Twój panel nie widzi PC, sprawdź, czy panel kolegi jest wyłączony, i poczekaj 1–2 minuty.
- PC same znajdują działający panel w sieci, także gdy Mac dostanie nowy adres IP.
  Trwa to ok. 1 minuty od uruchomienia panelu.
- Programy dodane w **Setup → Programs** i lista PC są zapisywane tylko na Macu, na którym je dodano (folder `data/`).
  Po większych zmianach skopiujcie `data/` i `files/apps/` na drugiego Maca.
- Mac musi być w tej samej sieci Wi-Fi co PC (`IAMSCHOOL`).

## 6. Gdy coś nie działa

| Objaw | Co zrobić |
|---|---|
| Panel nie widzi żadnego PC | Sprawdź, czy panel kolegi jest wyłączony, poczekaj 2 minuty. Sprawdź, czy Mac jest w sieci `IAMSCHOOL`. |
| `start.command` od razu się zamyka | Panel już działa w innym oknie albo port 8765 jest zajęty. Zamknij inne okna Terminala. |
| „Send” przy programie kończy się błędem | Sprawdź, czy masz folder `files/apps/` od kolegi. Duże programy instaluj partiami, Wi-Fi w klasie jest wolne. |
| Po aktualizacji PC na chwilę znikają z panelu | To normalne: PC pobierają nowego agenta, trwa to kilka minut. |

Szczegóły techniczne (po rosyjsku): `README.md`.
