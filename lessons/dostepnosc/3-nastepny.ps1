# Krok 3: zapisuje wynik obecnego klienta i daje następnego (nowy KLIENT.txt).
# Ustawień nie cofa: uczeń sam wyłącza ustawienia poprzedniego klienta, Check pokazuje, co zostało.
#HEAD
$s = Load-State
if (-not $s) { Write-Output 'brak lekcji: najpierw Start'; return }
if ([int]$s.round -ge $Cases.Count - 1) { Write-Output "to już ostatni klient ($($Cases.Count)/$($Cases.Count))"; return }
Mount-Hive
try {
  $i = Case-Of $s
  $t = Test-Case $i
  $s.scores = @(@($s.scores) | Where-Object { $_ }) + [pscustomobject]@{ c = $i; got = $t.ok.Count; max = $Cases[$i].checks.Count }
  $s.round = [int]$s.round + 1
  Save-State $s
  Write-Card $s
  Write-Output "zapisano: $($Cases[$i].name) $($t.ok.Count)/$($Cases[$i].checks.Count) | teraz klient $([int]$s.round + 1): $($Cases[(Case-Of $s)].name)"
} finally { Dismount-Hive }
