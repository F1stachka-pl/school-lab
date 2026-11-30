#!/bin/bash
# Kliknij dwa razy w Finderze: uruchamia stronę lekcji „Głos zamiast klawiatury” (9 klasa).
# Okno musi zostać otwarte do końca lekcji. Adresy dla uczniów i nauczyciela pokazują się poniżej.
cd "$(dirname "$0")" || exit 1
exec python3 lessons/glos/glos.py
