$c = Get-Content 'C:\ProgramData\labctl\config.json' -Raw | ConvertFrom-Json
$st = if ($c.student) { [string]$c.student } else { 'student' }
$sid = (Get-LocalUser $st).SID.Value
$hp = (Get-CimInstance Win32_UserProfile -Filter "SID='$sid'").LocalPath
if (-not $hp) { throw "$st jeszcze nie logował się na tym komputerze" }
$desk = Join-Path $hp 'Desktop'
$dir = Join-Path $desk 'Bałagan'
$task = Join-Path $desk 'ZADANIE - porządki.txt'
$bin = "C:\`$Recycle.Bin\$sid"
# Co ma trafić do którego folderu. Plik do zmiany nazwy i plik z Kosza mają osobne punkty.
$Groups = [ordered]@{
  'Zdjęcia'   = @('kot.jpg', 'pies.png', 'zachód słońca.jpg')
  'Muzyka'    = @('dzwonek.wav', 'melodia.wav', 'piosenka.wav')
  'Dokumenty' = @('wypracowanie.rtf', 'plan lekcji.txt', 'lista zakupów.txt', 'przepis na naleśniki.txt')
}
$Copies = @('kot - kopia.jpg', 'piosenka - kopia.wav', 'plan lekcji - kopia (2).txt')
$Rename = 'IMG_0041.jpg'   # ma się nazywać wycieczka.jpg i leżeć w folderze Zdjęcia
$Binned = 'ważne.txt'      # leży w Koszu, ma trafić do folderu Dokumenty
# Bez wielkich liter i polskich znaków: „Zdjecia” = „Zdjęcia”.
function Norm([string]$s) { (($s.Trim().ToLower() -replace 'ł', 'l').Normalize([Text.NormalizationForm]::FormD) -replace '\p{Mn}', '') }
