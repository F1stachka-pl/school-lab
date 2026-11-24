$c = Get-Content 'C:\ProgramData\labctl\config.json' -Raw | ConvertFrom-Json
$st = if ($c.student) { [string]$c.student } else { 'student' }
$sid = (Get-LocalUser $st).SID.Value
$hp = (Get-CimInstance Win32_UserProfile -Filter "SID='$sid'").LocalPath
if (-not $hp) { throw "$st jeszcze nie logował się na tym komputerze" }
$desk = Join-Path $hp 'Desktop'
$dir = Join-Path $desk 'Archiwa'
$task = Join-Path $desk 'ZADANIE - archiwa.txt'
$Trip = @('wycieczka-plan.txt', 'wycieczka-lista.txt', 'wycieczka-regulamin.txt')
$Proj = @('referat.txt', 'bibliografia.txt', 'notatki.txt')
$Comp = @('tekst.txt', 'zdjęcie.jpg', 'obraz.bmp')
$Doll = @('matrioszka.zip', 'warstwa2.zip', 'warstwa3.zip', 'sejf.zip', 'kod.txt', 'wycieczka.zip')
# Bez wielkich liter i polskich znaków: „Zdjęcie” = „zdjecie”.
function Norm([string]$s) { (($s.Trim().ToLower() -replace 'ł', 'l').Normalize([Text.NormalizationForm]::FormD) -replace '\p{Mn}', '') }
$Mine = @($Trip + $Proj + $Comp + $Doll | ForEach-Object { Norm $_ })
Add-Type -AssemblyName System.IO.Compression
# Nazwy plików w archiwum ZIP (bez folderów), znormalizowane; $null, gdy to nie jest poprawny ZIP.
function Zip-Names([string]$path) {
  try {
    $fs = [IO.File]::Open($path, 'Open', 'Read', 'ReadWrite, Delete')
    try {
      $z = New-Object IO.Compression.ZipArchive $fs, ([IO.Compression.ZipArchiveMode]::Read)
      try { , @($z.Entries | Where-Object { $_.Name } | ForEach-Object { Norm $_.Name }) } finally { $z.Dispose() }
    } finally { $fs.Dispose() }
  } catch { $null }
}
