# Krok 4: usuwa z pulpitu ucznia teczkę Sprawa, sprawa.zip, dossier.txt i kopie plików z teczki,
# które uczeń mógł wyciągnąć na pulpit (karta pokładowa, kopia zdjęcia, archiwum).
#HEAD
$n = 0
$items = @(Get-ChildItem -LiteralPath $desk -Force -ErrorAction SilentlyContinue | Where-Object {
  $_.Name -eq 'Sprawa' -or $_.Name -eq 'dossier.txt' -or $_.Name -like 'sprawa*.zip' -or
  $_.Name -like 'karta_pokladowa*' -or $_.Name -like 'kopia_[0-9][0-9][0-9][0-9]*' -or $_.Name -like 'prywatne*' -or
  $_.Name -eq 'dysk_udostepniony'
})
foreach ($i in $items) { Remove-Item -LiteralPath $i.FullName -Recurse -Force; $n++ }
Write-Output "usunięto: $n"
