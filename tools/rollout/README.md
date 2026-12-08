# Instalacje bez nauczyciela (tools/rollout)

Do użycia, kiedy trzeba coś zainstalować, a Mac wyjeżdża ze szkoły.

- **Komputer-źródło (seed)**: dopóki Mac jest w szkolnej sieci, kopiuje z panelu listę programów i ich pliki. Potem udostępnia je pozostałym komputerom na porcie 8766. O ustalonej godzinie (`--deadline`) sprząta po sobie i się wyłącza.
- **Pozostałe komputery (job)**: instalują programy z listy panelu, których im brakuje. Z opcją `--roblox` instalują też Roblox Studio na koncie ucznia. Na koniec wysyłają podsumowanie na ntfy i same się wyłączają. Godzina `--safety` (domyślnie 22:00) jest tylko zabezpieczeniem, gdyby coś się zawiesiło.
- VS Code i Antura pobierają się z internetu. LibreOffice, Scratch i „labctl repair” pochodzą z kopii na komputerze-źródle.

Uruchamiaj na Macu w folderze school-lab, przy włączonym panelu:

```
python3 tools/rollout/start.py --seed pc-12 --deadline 18:00 --roblox pc-05 pc-19
python3 tools/rollout/start.py --wait --from pc-12 --roblox pc-05   # pc-05 jest właśnie podłączany przez Setup
python3 tools/rollout/start.py --status pc-12 pc-05 pc-19
```

`--wait` czeka, aż komputer pojawi się w panelu i zaloguje się uczeń. Do tego czasu Mac musi być w szkolnej sieci.

**Status z domu:** aplikacja ntfy, temat `lab-lo-fd2e240ac21a15ed`, albo https://ntfy.sh/lab-lo-fd2e240ac21a15ed.
Na komputerach status jest w `C:\ProgramData\labctl\job.status` / `seed.status`, a log w `job.log` / `seed.log`.
Po zakończeniu zadania same się usuwają (`labctl-job`, `labctl-seed`, skrypty, reguła zapory `labctl-seed`). Logi zostają.

Uwagi:
- Komputer-źródło obsługuje jeden komputer naraz, więc pozostałe czekają w kolejce. Na 2–5 komputerów to wystarczy.
- Instalator Roblox Studio (`$RbxUrl`/`$RbxSha` w job.ps1) to wersja z 25.11.2026. Sam pobiera najnowsze Studio. Jeśli Roblox przestanie udostępniać ten plik, podmień link i sumę SHA-256.
- Zadania korzystają z agenta w wersji, która obsługuje `sync-apps-run source=<url>`. start.py najpierw aktualizuje agenta przez `labctl self-update`.
