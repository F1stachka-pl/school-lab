# Krok 2: czyta strony ucznia z folderu „Witryna” i sprawdza 10 punktów zadania.
# Pokazuje, czego brakuje. Niczego nie zmienia.
#HEAD
if (-not (Test-Path -LiteralPath $site)) { Write-Output 'brak folderu „Witryna”: najpierw Prepare'; return }
$o = 'IgnoreCase'
function Read-Page([string]$name) {
  $p = Join-Path $site $name
  if (-not (Test-Path -LiteralPath $p)) { return '' }
  [regex]::Replace([IO.File]::ReadAllText($p), '<!--[\s\S]*?-->', '')   # komentarze się nie liczą
}
$H = @{}; foreach ($n in $Pages) { $H[$n] = Read-Page $n }
$css = Read-Page 'styl.css'
$css = [regex]::Replace($css, '/\*[\s\S]*?\*/', '')
$all = $H.Values -join "`n"
# Wartości atrybutu href ze strony, bez "./" na początku.
function Hrefs([string]$h) { @([regex]::Matches($h, '<a\b[^>]*?href\s*=\s*["'']?([^"''\s>]*)', $o) | ForEach-Object { $_.Groups[1].Value -replace '^\./', '' }) }

$pts = [ordered]@{}
$titles = @($Pages | ForEach-Object {
  $t = [regex]::Match($H[$_], '<title[^>]*>([\s\S]*?)</title>', $o)
  if ($t.Success) { $t.Groups[1].Value.Trim() } else { '' } })
$pts['3 strony, różne title'] = @($titles | Where-Object { -not $_ -or $_ -eq 'Document' }).Count -eq 0 -and
  @($titles | Select-Object -Unique).Count -eq 3
$pts['menu na każdej stronie'] = -not ($Pages | Where-Object {
  $hr = Hrefs $H[$_]; $me = $_
  @($Pages | Where-Object { $_ -ne $me -and $hr -notcontains $_ }).Count })
$pl = $H['plan.html']
$pts['tabela z th'] = [regex]::IsMatch($pl, '<table[\s>]', $o) -and [regex]::IsMatch($pl, '<th[\s>]', $o) -and
  [regex]::Matches($pl, '<tr[\s>]', $o).Count -ge 5
$pts['ol (3× li)'] = [bool](@([regex]::Matches($all, '<ol[\s>][\s\S]*?</ol>', $o) | Where-Object {
  [regex]::Matches($_.Value, '<li[\s>]', $o).Count -ge 3 }).Count)
$pts['nowa karta'] = [regex]::IsMatch($all, '<a\b[^>]*target\s*=\s*["'']?_blank', $o)
$pts['mailto'] = [regex]::IsMatch($H['kontakt.html'], '<a\b[^>]*href\s*=\s*["'']?mailto:\S+@', $o)
# Kotwice: co najmniej 3 linki #x w plan.html, dla których w plan.html jest id="x".
$ids = @([regex]::Matches($pl, '\bid\s*=\s*["'']?([^"''\s>]+)', $o) | ForEach-Object { $_.Groups[1].Value })
$pts['kotwice (3 dni)'] = @(Hrefs $pl | Where-Object { $_ -match '^#.' -and $ids -contains $_.Substring(1) } | Select-Object -Unique).Count -ge 3
$pts['zdjęcie-link'] = [regex]::IsMatch($all, '<a\b[^>]*href\s*=\s*["'']?[^"''\s>]+\.(jpe?g|png|gif|webp)\b[^>]*>(?:(?!</a>)[\s\S])*?<img\b', $o)
$pts['styl.css na 3 stronach'] = $css.Trim() -and -not ($Pages | Where-Object {
  -not [regex]::IsMatch($H[$_], '<link\b[^>]*href\s*=\s*["'']?(\./)?styl\.css', $o) })
$pts['ramki tabeli w CSS'] = [regex]::IsMatch($css, '(^|[},\s])(table|td|th)\b[^{]*\{[^}]*\bborder(-(top|bottom|left|right))?\s*:', $o)
$miss = @($pts.Keys | Where-Object { -not $pts[$_] })

$line = "wynik: $(10 - $miss.Count)/10"
$empty = @($Pages | Where-Object { -not $H[$_].Trim() })
if ($empty.Count -eq 3) { $line += ' | wszystkie strony puste' }
elseif ($miss.Count) { $line += ' | brak: ' + ($miss -join ', ') }
# Odcisk pracy (bez spacji i wielkich liter): panel zaznacza, gdy dwa komputery mają tę samą stronę.
$work = (($all + $css) -replace '\s+', '').ToLower()
if ($work.Length -gt 300) {
  $sha = [Security.Cryptography.SHA256]::Create()
  $line += ' | odcisk: ' + (-join ($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($work))[0..5] | ForEach-Object { $_.ToString('x2') }))
}
Write-Output $line
