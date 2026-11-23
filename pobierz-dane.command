#!/bin/bash
# Kliknij dwa razy w Finderze. Pobiera to, czego nie ma w repozytorium:
#   data/        - z zaszyfrowanego pliku data.enc (haslo od kolegi, przekazane telefonicznie)
#   files/apps/  - instalatory programow z GitHub Release "instalatory"
# Obecny folder data/ (jesli jest) zostaje jako kopia data.bak-<data>.
cd "$(dirname "$0")" || exit 1
REPO="293548/school-lab"
set -e

echo "== 1/2: dane panelu (data/)"
if [ ! -f data.enc ]; then echo "Brak pliku data.enc. Najpierw pobierz aktualizacje w GitHub Desktop (Fetch/Pull)."; read -r -p "Enter zamyka okno"; exit 1; fi
read -r -s -p "Haslo do danych (litery nie sa widoczne): " LABPW; echo
export LABPW
TMP=$(mktemp -d)
if ! openssl enc -d -aes-256-cbc -pbkdf2 -iter 200000 -pass env:LABPW -in data.enc | tar xzf - -C "$TMP"; then
  rm -rf "$TMP"; echo "Zle haslo albo uszkodzony plik. Uruchom ponownie."; read -r -p "Enter zamyka okno"; exit 1
fi
if [ -d data ]; then mv data "data.bak-$(date +%Y%m%d-%H%M%S)"; echo "Stary data/ zachowany jako kopia."; fi
mv "$TMP/data" data && rm -rf "$TMP"
chmod 700 data; chmod 600 data/id_ed25519
echo "data/ gotowe."

echo "== 2/2: instalatory programow (files/apps/, ok. 580 MB)"
GH=$(command -v gh || true)
if [ -z "$GH" ]; then
  # Oficjalny program GitHub (gh), tylko do pobrania instalatorow; nic nie instaluje w systemie.
  ARCH=$(uname -m); [ "$ARCH" = "x86_64" ] && ARCH=amd64
  V=2.105.0; F="gh_${V}_macOS_${ARCH}.zip"; D="$HOME/.school-lab-gh"
  mkdir -p "$D"
  if [ ! -x "$D/gh_${V}_macOS_${ARCH}/bin/gh" ]; then
    curl -fsSL -o "$D/$F" "https://github.com/cli/cli/releases/download/v$V/$F"
    curl -fsSL -o "$D/sums.txt" "https://github.com/cli/cli/releases/download/v$V/gh_${V}_checksums.txt"
    (cd "$D" && grep " $F\$" sums.txt | shasum -a 256 -c -) && (cd "$D" && unzip -qo "$F")
  fi
  GH="$D/gh_${V}_macOS_${ARCH}/bin/gh"
fi
if ! "$GH" auth status >/dev/null 2>&1; then
  echo "Zaloguj sie do GitHub: nacisnij Enter, w przegladarce wpisz pokazany kod i kliknij Authorize."
  "$GH" auth login --web --git-protocol https --hostname github.com
fi
mkdir -p files/apps
"$GH" release download instalatory --repo "$REPO" --dir files/apps --skip-existing
echo
echo "Gotowe. Uruchom panel: start.command"
read -r -p "Enter zamyka okno"
