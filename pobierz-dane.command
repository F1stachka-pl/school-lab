#!/bin/bash
# Kliknij dwa razy w Finderze. Pobiera to, czego nie ma w repozytorium w zwyklej postaci:
#   data/        - z zaszyfrowanego pliku data.enc (haslo od kolegi, przekazane telefonicznie)
#   lekcja OSINT - klucz odpowiedzi i sprawdzanie, z zaszyfrowanego lessons.enc (to samo haslo)
#   files/apps/  - instalatory programow z GitHub Release "instalatory" (logowanie do GitHub)
# Obecny folder data/ (jesli jest) zostaje jako kopia data.bak-<data>.
cd "$(dirname "$0")" || exit 1

stop() { echo "$1"; read -r -p "Enter zamyka okno"; exit 1; }
dec() { openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 -pass env:LABPW -in "$1"; }

echo "== 1/3: dane panelu (data/)"
[ -f data.enc ] || stop "Brak pliku data.enc. Najpierw pobierz aktualizacje w GitHub Desktop (Fetch/Pull)."
read -r -s -p "Haslo do danych (litery nie sa widoczne): " LABPW; echo
export LABPW
TMP=$(mktemp -d)
if ! dec data.enc 2>/dev/null | tar xzf - -C "$TMP" 2>/dev/null; then
  rm -rf "$TMP"; stop "Zle haslo albo uszkodzony plik. Uruchom ponownie."
fi
if [ -d data ]; then mv data "data.bak-$(date +%Y%m%d-%H%M%S)"; echo "Stary data/ zachowany jako kopia."; fi
mv "$TMP/data" data && rm -rf "$TMP"
chmod 700 data; chmod 600 data/id_ed25519
echo "data/ gotowe."

echo "== 2/3: lekcja OSINT (klucz odpowiedzi, sprawdzanie)"
if [ -f lessons.enc ]; then
  dec lessons.enc | tar xzf - && echo "Lekcje gotowe."
fi

echo "== 3/3: instalatory programow (files/apps/, ok. 580 MB)"
# Repozytorium jest prywatne: instalatory pobiera oficjalny program GitHub (gh) po zalogowaniu.
GH=$(command -v gh || true)
if [ -z "$GH" ]; then
  ARCH=$(uname -m); [ "$ARCH" = "x86_64" ] && ARCH=amd64
  V=2.105.0; F="gh_${V}_macOS_${ARCH}.zip"; D="$HOME/.school-lab-gh"
  GH="$D/gh_${V}_macOS_${ARCH}/bin/gh"
  if [ ! -x "$GH" ]; then
    mkdir -p "$D"
    curl -fsSL -o "$D/$F" "https://github.com/cli/cli/releases/download/v$V/$F" \
      && curl -fsSL -o "$D/sums.txt" "https://github.com/cli/cli/releases/download/v$V/gh_${V}_checksums.txt" \
      && (cd "$D" && grep " $F\$" sums.txt | shasum -a 256 -c - && unzip -qo "$F") \
      || stop "Nie udalo sie pobrac programu gh. Sprawdz internet."
  fi
fi
if ! "$GH" auth status >/dev/null 2>&1; then
  echo "Zaloguj sie do GitHub (konto z dostepem do repozytorium): nacisnij Enter,"
  echo "w przegladarce wpisz pokazany kod i kliknij Authorize."
  "$GH" auth login --web --git-protocol https --hostname github.com || stop "Logowanie nie powiodlo sie."
fi
mkdir -p files/apps
"$GH" release download instalatory --repo 293548/school-lab --dir files/apps --skip-existing \
  || stop "Nie udalo sie pobrac instalatorow. Uruchom ponownie."
echo
echo "Gotowe. Uruchom panel: start.command"
read -r -p "Enter zamyka okno"
