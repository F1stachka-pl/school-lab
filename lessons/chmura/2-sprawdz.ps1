# Krok 2: pyta Chmurę klasy o punkty kont, na które ktoś zalogował się z tego komputera od
# Prepare (dwie osoby przy komputerze: liczy się punkt każdej z nich). Plakat pobrany przez
# link albo zapisany gdzie indziej: szuka go też w plikach ucznia po odcisku. Niczego nie zmienia.
#HEAD
#LIB
$st8 = $null
try { $st8 = Get-Content -LiteralPath $state -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json } catch { }
$since = if ($st8) { [long]$st8.t } else { [DateTimeOffset]::UtcNow.AddHours(-3).ToUnixTimeSeconds() }
try { $r = Cloud "/api/wynik?since=$since" } catch { Write-Output "błąd: Chmura klasy nie odpowiada ($cloud): $($_.Exception.Message)"; return }
$pts = [ordered]@{}
foreach ($p in @($r.points)) { $pts[[string]$p[0]] = [bool]$p[1] }
$notes = New-Object Collections.ArrayList
foreach ($n in @($r.notes)) { if ($n) { [void]$notes.Add([string]$n) } }
$key = @($pts.Keys | Where-Object { $_ -like '11 *' })
if ($key.Count -and -not $pts[$key[0]] -and $r.poster) {
  $from = [DateTimeOffset]::FromUnixTimeSeconds($since).LocalDateTime.AddSeconds(-5)
  $got = @(Student-Roots $hp | ForEach-Object { Files $_ } | Where-Object { $_.Length -lt 5MB -and ($_.LastWriteTime -ge $from -or $_.CreationTime -ge $from) -and (Sha $_.FullName) -eq $r.poster })
  if ($got.Count) { $pts[$key[0]] = $true }
}
$miss = @($pts.Keys | Where-Object { -not $pts[$_] })
$line = "wynik: $($pts.Count - $miss.Count)/$($pts.Count) | quiz: $($r.quiz)/$($r.quizMax) | bonus: $($r.bonus)/1"
if (-not @($r.names).Count) { $line += ' | brak: nikt nie zalogował się do Chmury klasy z tego komputera' }
elseif ($miss.Count) { $line += ' | brak: ' + ($miss -join ', ') }
if (@($r.names).Count) { [void]$notes.Insert(0, 'konto: ' + (@($r.names) -join ' + ')) }
if ($notes.Count) { $line += ' | uwagi: ' + ($notes -join ', ') }
Write-Output $line
