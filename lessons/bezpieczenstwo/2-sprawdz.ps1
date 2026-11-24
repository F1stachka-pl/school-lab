# Krok 2: liczy punkty: 6 napraw komputera, 8 pytań o zagrożenia, 6 pytań o oszustwa (razem 20).
# Pokazuje, czego brakuje. Niczego nie zmienia.
#HEAD
# Test: 1-8 litera zagrożenia, 9-14 phishing (t = TAK, oszustwo; n = NIE).
$Key = @{ 1 = 'd'; 2 = 'e'; 3 = 'c'; 4 = 'a'; 5 = 'b'; 6 = 'g'; 7 = 'f'; 8 = 'h'
  9 = 't'; 10 = 'n'; 11 = 't'; 12 = 'n'; 13 = 't'; 14 = 't' }

# Zaszyfrowany: ODF z hasłem (manifest z encryption-data albo encrypted-package) lub OOXML z hasłem (kontener OLE).
function Test-Encrypted($f) {
  try {
    $fs = [IO.File]::Open($f.FullName, 'Open', 'Read', 'ReadWrite, Delete')
    try {
      $h = New-Object byte[] 4; [void]$fs.Read($h, 0, 4); [void]$fs.Seek(0, 'Begin')
      if ([BitConverter]::ToString($h) -eq 'D0-CF-11-E0') { return @('.docx', '.xlsx', '.pptx') -contains $f.Extension.ToLower() }
      if ([BitConverter]::ToString($h) -ne '50-4B-03-04') { return $false }
      Add-Type -AssemblyName System.IO.Compression
      $z = New-Object IO.Compression.ZipArchive $fs, ([IO.Compression.ZipArchiveMode]::Read), $true
      try {
        if ($z.GetEntry('encrypted-package')) { return $true }
        $m = $z.GetEntry('META-INF/manifest.xml')
        if (-not $m) { return $false }
        $r = New-Object IO.StreamReader $m.Open()
        try { return $r.ReadToEnd() -match 'encryption-data' } finally { $r.Dispose() }
      } finally { $z.Dispose() }
    } finally { $fs.Dispose() }
  } catch { return $false }
}
if (-not (Test-Path $snapF)) { Write-Output 'brak lekcji: najpierw Prepare'; return }
$pts = [ordered]@{}
$inBin = @(Bin-Items | Where-Object { (Norm (Split-Path $_.Path -Leaf)) -eq 'hasla.txt' }).Count
$pts['hasła.txt' + $(if ($inBin) { ' (jest w Koszu)' } else { '' })] = -not (Test-Path -LiteralPath $pass) -and -not $inBin
Mount-Hive
try {
  $pts['rozszerzenia'] = "$(Val $AdvKey 'HideFileExt')" -eq '0'
  # Menedżer zadań wyłącza wpis bajtem 03 (włączony: 02). @(): funkcja oddaje byte[] jako listę.
  $appr = @(Val $ApprKey $RunName)
  $pts['autostart'] = -not (Val $RunKey $RunName) -or ([int]$appr[0] -band 1)
} finally { Dismount-Hive }
$pts['faktura'] = -not (Test-Path -LiteralPath $inv)
$pts['keylogger'] = -not (Test-Path -LiteralPath $spy)
$files = @(Data-Files)
$plain = @($files | Where-Object { -not (Test-Encrypted $_) })
$why = if (-not $files.Count) { ' (brak pliku)' } elseif ($plain.Count) { " (bez hasła: $(@($plain | ForEach-Object { $_.Name }) -join ', '))" } else { '' }
$pts["dane uczniów$why"] = $files.Count -and -not $plain.Count
$fix = @($pts.Keys | Where-Object { -not $pts[$_] })

# Test: numer pytania, a pierwsza linia ze znakiem = po nim niesie odpowiedź (pytanie bywa w 2 liniach).
$ans = @{}
if (Test-Path -LiteralPath $task) {
  $on = $false; $q = 0
  foreach ($l in [IO.File]::ReadAllLines($task)) {
    if ((Norm $l) -like 'czesc 2*') { $on = $true }
    if (-not $on) { continue }
    if ($l -match '^\s*(\d{1,2})\.\s') { $q = [int]$Matches[1] }
    if ($q -and $l -match '=([^=]*)$') {
      if (-not $ans.ContainsKey($q)) { $ans[$q] = (Norm $Matches[1]) -replace '[^a-z]', '' }
      $q = 0
    }
  }
}
$bad = @(foreach ($k in 1..14) { $a = [string]$ans[$k]; if (-not $a -or $a[0] -ne $Key[$k]) { $k } })
$quiz = @($bad | Where-Object { $_ -le 8 }); $scam = @($bad | Where-Object { $_ -gt 8 })
$got = 20 - $fix.Count - $bad.Count
$line = "wynik: $got/20 | naprawy $(6 - $fix.Count)/6, zagrożenia $(8 - $quiz.Count)/8, oszustwa $(6 - $scam.Count)/6"
if (-not (Test-Path -LiteralPath $task)) { $line += ' | brak pliku ZADANIE' }
if ($fix.Count) { $line += ' | do naprawy: ' + ($fix -join ', ') }
if ($bad.Count) { $line += ' | złe odpowiedzi: ' + ($bad -join ', ') }
Write-Output $line
