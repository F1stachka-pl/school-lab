#!/bin/bash
# Kliknij dwa razy w Finderze. Pobiera to, czego nie ma w repozytorium w zwyklej postaci:
#   data/        - z zaszyfrowanego pliku data.enc (haslo od kolegi, przekazane telefonicznie)
#   lekcja OSINT - klucz odpowiedzi i sprawdzanie, z zaszyfrowanego lessons.enc (to samo haslo)
#   files/apps/  - instalatory programow z GitHub Release "instalatory" (bez konta GitHub)
# Obecny folder data/ (jesli jest) zostaje jako kopia data.bak-<data>.
cd "$(dirname "$0")" || exit 1
REL="https://github.com/293548/school-lab/releases/download/instalatory"
APPS="2bd709e9.exe 64abaa66.msi"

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
mkdir -p files/apps
for f in $APPS; do
  if [ -f "files/apps/$f" ]; then echo "$f: jest"; continue; fi
  echo "$f: pobieram..."
  curl -fL --retry 5 -C - -o "files/apps/$f.part" "$REL/$f" && mv "files/apps/$f.part" "files/apps/$f" \
    || stop "Nie udalo sie pobrac $f. Sprawdz internet i uruchom ponownie (pobieranie wznowi sie)."
done
echo
echo "Gotowe. Uruchom panel: start.command"
read -r -p "Enter zamyka okno"
