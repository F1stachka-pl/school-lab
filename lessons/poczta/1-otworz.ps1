# Lekcja „Poczta”, krok 1: otwiera Gmail w przeglądarce ucznia (jak przycisk Open URL w panelu).
# Internet trzeba włączyć osobno.
#HEAD
$u = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes('https://mail.google.com'))
& 'C:\ProgramData\labctl\labctl.cmd' open-url $u
