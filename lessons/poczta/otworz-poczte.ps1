# Lekcja „Poczta”: otwiera Pocztę klasową (poczta.py na Macu nauczyciela, port 8770)
# w przeglądarce ucznia. Działa bez internetu: Mac jest w sieci klasy.
#HEAD
$u = 'http://' + ([uri]$c.server).Host + ':8770/'
& 'C:\ProgramData\labctl\labctl.cmd' open-url ([Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($u)))
