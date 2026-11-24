#!/bin/bash
# Kliknij dwa razy w Finderze: uruchamia Pocztę klasową (lekcja e-mail, 7 klasa).
# Okno musi zostać otwarte do końca lekcji. Adres nauczyciela pokazuje się poniżej.
cd "$(dirname "$0")" || exit 1
exec python3 lessons/poczta/poczta.py
