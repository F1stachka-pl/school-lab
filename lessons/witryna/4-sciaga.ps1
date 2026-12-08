# Krok 4: zapisuje nową ściągę w folderze „Witryna”. Strony ucznia zostają bez zmian.
#HEAD
if (-not (Test-Path -LiteralPath $site)) { Write-Output 'brak folderu „Witryna”: najpierw Prepare'; return }
Save-Sciaga
Write-Output 'ściąga zaktualizowana (odśwież ją w przeglądarce: F5)'
