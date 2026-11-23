# Lekcja „Ułatwienia dostępu”, krok 1: zapisuje obecne ustawienia ucznia (Reset je przywróci),
# daje komputerowi pierwszego klienta (pc-01 klient 1, pc-02 klient 2, ...) i kładzie KLIENT.txt
# na pulpit. Zapisu z niedokończonej lekcji (bez Reset) nie nadpisuje.
#HEAD
Mount-Hive
try {
  $msg = @()
  if (Test-Path $snapF) {
    $msg += "uwaga: zostawiam zapis ustawień z $((Get-Item $snapF).LastWriteTime.ToString('dd.MM HH:mm')) (poprzednia lekcja bez Reset)"
  } else {
    $snap = foreach ($s in $Settings) {
      $v = $null; $kind = $null
      try { $key = Get-Item -LiteralPath "$R\$($s[0])" -ErrorAction Stop; if ($key.GetValueNames() -contains $s[1]) { $v = $key.GetValue($s[1], $null, 'DoNotExpandEnvironmentNames'); $kind = [string]$key.GetValueKind($s[1]) } } catch { }
      [pscustomobject]@{ k = $s[0]; n = $s[1]; kind = $kind; v = $v }
    }
    [IO.File]::WriteAllText($snapF, (ConvertTo-Json @($snap) -Depth 4))
  }
  $n = [int]($env:COMPUTERNAME -replace '\D', '')
  $state = [pscustomobject]@{ first = [math]::Max(0, $n - 1) % $Cases.Count; round = 0; scores = @(); base = @() }
  $base = @()
  for ($i = 0; $i -lt $Cases.Count; $i++) { foreach ($k in (Test-Case $i).ok) { $base += "$i|$k" } }
  $state.base = $base
  Save-State $state
  Write-Card $state
  $msg = @("gotowe: klient 1: $($Cases[(Case-Of $state)].name), KLIENT.txt na pulpicie") + $msg
  if ($base.Count) { $msg += "już włączone na starcie (nie liczy się jako pozostałość): $(@($base | ForEach-Object { ($_ -split '\|', 2)[1] }) -join ', ')" }
  $msg | ForEach-Object { Write-Output $_ }
} finally { Dismount-Hive }
