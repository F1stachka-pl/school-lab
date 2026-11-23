# Krok 2: sprawdza ustawienia obecnego klienta. Pokazuje, czego brakuje, i co zostało włączone
# od poprzednich klientów. Niczego nie zmienia.
#HEAD
$s = Load-State
if (-not $s) { Write-Output 'brak lekcji: najpierw Start'; return }
Mount-Hive
try {
  $i = Case-Of $s
  $t = Test-Case $i
  $max = $Cases[$i].checks.Count
  $sum = 0; $all = 0
  foreach ($x in @($s.scores)) { if ($x) { $sum += [int]$x.got; $all += [int]$x.max } }
  $line = "klient $([int]$s.round + 1)/$($Cases.Count) $($Cases[$i].name): $($t.ok.Count)/$max"
  if ($t.miss.Count) { $line += ' | brak: ' + ($t.miss -join ', ') }
  $left = @(Leftovers $s $i)
  if ($left.Count) { $line += ' | zostało od poprzednich: ' + ($left -join ', ') }
  $line += " | razem: $($sum + $t.ok.Count)/$($all + $max)"
  if (-not (Student-Session)) { $line += ' | uczeń niezalogowany' }
  Write-Output $line
} finally { Dismount-Hive }
