# Krok 4: przywraca na miejsce wszystko, co zabrała „awaria” (wszystkie razy). Niczego nie
# usuwa, dopóki plik nie wróci: jeśli coś się nie uda, zostaje w schowku do następnej próby.
& reg.exe delete 'HKLM\SOFTWARE\Policies\Microsoft\Windows\System' /v AllowClipboardHistory /f 2>$null | Out-Null
$root = 'C:\ProgramData\labctl\lesson-trash'
$n = 0; $bad = 0
foreach ($d in @(Get-ChildItem -LiteralPath $root -Directory -ErrorAction SilentlyContinue | Sort-Object Name)) {
  $man = Join-Path $d.FullName 'manifest.tsv'
  if (-not (Test-Path -LiteralPath $man)) { continue }
  $lines = $null
  try { $lines = [IO.File]::ReadAllLines($man, [Text.Encoding]::UTF8) } catch { }
  if ($null -eq $lines) { $bad++; Write-Output "nie da się odczytać spisu: $man"; continue }
  foreach ($line in $lines) {
    $kind, $id, $to = $line -split "`t", 3
    if (-not $to) { continue }
    try {
      if ($kind -eq 'D') { [void][IO.Directory]::CreateDirectory($to); continue }
      $from = Join-Path $d.FullName $id
      if (-not (Test-Path -LiteralPath $from)) { continue }   # nie zabrano albo już przywrócono
      $dir = [IO.Path]::GetDirectoryName($to)
      [void][IO.Directory]::CreateDirectory($dir)
      if (Test-Path -LiteralPath $to) { $to = Join-Path $dir ([IO.Path]::GetFileNameWithoutExtension($to) + ' (przywrócony)' + [IO.Path]::GetExtension($to)) }
      Move-Item -LiteralPath $from -Destination $to -Force -ErrorAction Stop
      Write-Output "przywrócono: $to"; $n++
    } catch { $bad++; Write-Output "nie udało się: $to ($($_.Exception.Message))" }
  }
  # Schowek znika dopiero wtedy, gdy został w nim tylko spis.
  if (-not @(Get-ChildItem -LiteralPath $d.FullName -Force | Where-Object { $_.Name -ne 'manifest.tsv' }).Count) {
    Remove-Item -LiteralPath $d.FullName -Recurse -Force -ErrorAction SilentlyContinue
  }
}
Write-Output "przywrócono: $n"
if ($bad) { throw "nie przywrócono: $bad (zostają w $root, uruchom krok ponownie)" }
