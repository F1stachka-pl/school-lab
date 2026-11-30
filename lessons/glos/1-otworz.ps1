# Lekcja „Głos zamiast klawiatury”: otwiera stronę lekcji (glos.py na Macu nauczyciela, port 8771)
# w przeglądarce ucznia. Działa bez internetu: Mac jest w sieci klasy. Uczniowie dyktują na telefonach.
#HEAD
$u = 'http://' + ([uri]$c.server).Host + ':8771/'
& 'C:\ProgramData\labctl\labctl.cmd' open-url ([Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($u)))
