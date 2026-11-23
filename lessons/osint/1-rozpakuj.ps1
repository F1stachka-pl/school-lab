# Lekcja „OSINT”, krok 2: z sprawa.zip (wysłany krokiem „Send Case”) wyjmuje teczkę tego komputera
# (pc-07 dostaje sprawa_07) do folderu Sprawa na pulpicie ucznia i kładzie obok dossier.txt.
# Inne teczki nie trafiają na komputer. Istniejącego dossier.txt nie nadpisuje.
#HEAD
$zip = Get-ChildItem -LiteralPath $desk -Filter 'sprawa*.zip' -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending | Select-Object -First 1
$dir = Join-Path $desk 'Sprawa'
if (-not $zip) {
  if (Test-Path -LiteralPath $dir) { Write-Output 'teczka już rozpakowana'; return }
  throw 'brak sprawa.zip na pulpicie: najpierw „Send Case” (plik lessons/osint/sprawa.zip)'
}
$n = [int]($env:COMPUTERNAME -replace '\D', '')
if (-not $n) { throw "nie da się ustalić numeru komputera z nazwy $env:COMPUTERNAME" }
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
$z = [IO.Compression.ZipFile]::OpenRead($zip.FullName)
try {
  $count = @($z.Entries | Where-Object { $_.FullName -match '^sprawa_\d+/dossier\.txt$' }).Count
  if (-not $count) { throw "$($zip.Name) nie zawiera teczek" }
  $k = '{0:D2}' -f ((($n - 1) % $count) + 1)
  $pre = "sprawa_$k/"
  $items = @($z.Entries | Where-Object { $_.FullName.StartsWith($pre) -and $_.Name })
  if (Test-Path -LiteralPath $dir) { Remove-Item -LiteralPath $dir -Recurse -Force }
  foreach ($e in $items) {
    $to = Join-Path $desk ($e.FullName.Substring($pre.Length) -replace '/', '\')
    if ($e.Name -eq 'dossier.txt' -and (Test-Path -LiteralPath $to)) { continue }
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($to))
    [IO.Compression.ZipFileExtensions]::ExtractToFile($e, $to, $true)
  }
} finally { $z.Dispose() }
Remove-Item -LiteralPath $zip.FullName -Force
Write-Output "gotowe: teczka $k, $(@(Get-ChildItem -LiteralPath $dir -Recurse -File).Count) plików w $dir, dossier.txt jest"
