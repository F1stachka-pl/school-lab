# Panel klasy: instrukcja dla drugiego nauczyciela

Panel działa na Macu (`server.py` i folder `web/`). Na każdym z 21 komputerów z Windows 10 działa agent `labctl` (folder `agent/`).
Każdy z nas uruchamia panel na swoim Macu. Oba Maki muszą mieć **tę samą wersję** z tego repozytorium.

> **Dlaczego ta sama wersja jest ważna:** panel porównuje agenta na PC ze swoim folderem `agent/`. Jeśli Twoja kopia jest starsza,
> Twój panel „zaktualizuje” wszystkie PC do starej wersji. Stary agent nie umie sam znaleźć panelu po zmianie adresu IP Maca.
> **Przed każdym uruchomieniem panelu pobierz aktualizację** (punkt 3).

## 1. Czego nie ma w repozytorium w zwykłej postaci

- **`data/`**: klucz SSH, który daje pełny dostęp do wszystkich PC, token i hasło panelu oraz lista PC.
  W repozytorium jest tylko jako zaszyfrowany plik **`data.enc`**. Hasło dostaniesz od kolegi **telefonicznie albo osobiście**.
  Nie zapisuj go w mailu ani w komunikatorze. Nigdy nie wrzucaj odszyfrowanego folderu `data/` do repozytorium.
- **Klucz odpowiedzi i sprawdzanie lekcji OSINT** (`klucz.txt`, `2-sprawdz.ps1`, `make-sprawa.py`):
  są w zaszyfrowanym pliku **`lessons.enc`**, z tym samym hasłem. Nie dodawaj ich do repozytorium w zwykłej postaci.
- **`files/apps/`**: instalatory programów (LibreOffice ma 373 MB). Leżą w GitHub jako Release **„instalatory”**.
  Bez nich panel działa, ale przycisk **Send** przy programie nie zadziała.

Wszystko pobiera i rozpakowuje **`pobierz-dane.command`** (punkt 2, krok 3).

Repozytorium jest **prywatne**: dostęp mają tylko konta `293548` i `F1stachka-pl`.

## 2. Pierwsze pobranie

1. Zainstaluj **GitHub Desktop**: https://desktop.github.com. Zaloguj się kontem GitHub z dostępem do repozytorium
   (**Sign in to GitHub.com**).
2. W GitHub Desktop: **File → Clone repository** → zakładka **GitHub.com** → wybierz `293548/school-lab`.
   W polu **Local path** wybierz Biurko (`Desktop`). Kliknij **Clone**.
3. W Finderze otwórz `Desktop/school-lab` i kliknij dwa razy **`pobierz-dane.command`**.
   Jeśli macOS zablokuje plik: kliknij go prawym przyciskiem → **Otwórz** → **Otwórz**.
   - Wpisz hasło do danych od kolegi i naciśnij **Enter**. Podczas wpisywania nie widać znaków.
   - Za pierwszym razem skrypt poprosi o zalogowanie do GitHub: naciśnij **Enter**, w przeglądarce wpisz pokazany kod i kliknij **Authorize**.
   - Pobieranie instalatorów (ok. 580 MB) trwa kilka minut. Na końcu pojawi się „Gotowe”.
     Jeśli internet się zerwie, uruchom skrypt ponownie: pobieranie wznowi się.
   - Jeśli masz już starą kopię `data/`, skrypt zachowa ją jako `data.bak-…`.
4. Jeśli macOS poprosi o „narzędzia wiersza poleceń” (python3), kliknij **Instaluj** i poczekaj.

Gdy kolega zmieni dane (nowe programy, nowe PC), poinformuje Cię. Wtedy zrób **Pull** i uruchom `pobierz-dane.command` ponownie.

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
  Po większych zmianach trzeba zaktualizować `data.enc` i Release „instalatory” (Claude Code zrobi to na prośbę), a drugi Mac uruchamia `pobierz-dane.command`.
- Mac musi być w tej samej sieci Wi-Fi co PC (`IAMSCHOOL`).

## 6. Gdy coś nie działa

| Objaw | Co zrobić |
|---|---|
| Panel nie widzi żadnego PC | Sprawdź, czy panel kolegi jest wyłączony, poczekaj 2 minuty. Sprawdź, czy Mac jest w sieci `IAMSCHOOL`. |
| `start.command` od razu się zamyka | Panel już działa w innym oknie albo port 8765 jest zajęty. Zamknij inne okna Terminala. |
| „Send” przy programie kończy się błędem | Sprawdź, czy masz folder `files/apps/` (uruchom ponownie `pobierz-dane.command`). Duże programy instaluj partiami, Wi-Fi w klasie jest wolne. |
| `pobierz-dane.command` pisze „Zle haslo” | Wpisz hasło jeszcze raz, dokładnie z myślnikami i małymi literami. |
| Po aktualizacji PC na chwilę znikają z panelu | To normalne: PC pobierają nowego agenta, trwa to kilka minut. |

Szczegóły techniczne (po rosyjsku): `README.md`.
