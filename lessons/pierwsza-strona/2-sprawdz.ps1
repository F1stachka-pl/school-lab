# Krok 2: czyta index.html ucznia i sprawdza 8 elementów strony. Pokazuje, czego brakuje.
# Niczego nie zmienia.
#HEAD
if (-not (Test-Path -LiteralPath $site)) { Write-Output 'brak folderu „Moja strona”: najpierw Prepare'; return }
$h = ''
if (Test-Path -LiteralPath $page) { $h = [IO.File]::ReadAllText($page) }
$h = [regex]::Replace($h, '<!--[\s\S]*?-->', '')   # komentarze się nie liczą
$o = 'IgnoreCase'
$pts = [ordered]@{}
$t = [regex]::Match($h, '<title[^>]*>([\s\S]*?)</title>', $o)
$pts['title'] = $t.Success -and $t.Groups[1].Value.Trim() -and $t.Groups[1].Value.Trim() -ne 'Document'
$pts['h1'] = [regex]::IsMatch($h, '<h1[^>]*>\s*[^<\s][\s\S]*?</h1>', $o)
$pts['2× p'] = [regex]::Matches($h, '<p[\s>]', $o).Count -ge 2
$pts['ul + 3× li'] = [regex]::IsMatch($h, '<ul[\s>]', $o) -and [regex]::Matches($h, '<li[\s>]', $o).Count -ge 3
$pts['img z alt'] = [bool](@([regex]::Matches($h, '<img\b[^>]*>', $o) | Where-Object {
  $_.Value -match 'src\s*=\s*["'']?[^"''\s>]' -and $_.Value -match 'alt\s*=\s*("[^"]*\S[^"]*"|''[^'']*\S[^'']*''|[^"''\s>]+)' }).Count)
$pts['link'] = [regex]::IsMatch($h, '<a\b[^>]*href\s*=\s*["'']?[^"''\s>]', $o)
$pts['CSS'] = [regex]::IsMatch($h, '<style[^>]*>[\s\S]*?(color|background)\s*:[\s\S]*?</style>', $o) -or
  [regex]::IsMatch($h, 'style\s*=\s*["''][^"'']*(color|background)\s*:', $o)
$pts['przycisk z alert'] = [regex]::IsMatch($h, '<button[\s>]', $o) -and [regex]::IsMatch($h, 'alert\s*\(', $o)
$miss = @($pts.Keys | Where-Object { -not $pts[$_] })

$line = "wynik: $(8 - $miss.Count)/8"
if (-not $h.Trim()) {
  $other = @(Get-ChildItem -LiteralPath $site -File -Force | Where-Object { $_.Name -like 'index*' -and $_.Name -ne 'index.html' } | ForEach-Object Name)
  $line += ' | index.html pusty' + $(if ($other.Count) { " (jest: $($other -join ', '))" } else { '' })
} elseif ($miss.Count) { $line += ' | brak: ' + ($miss -join ', ') }
Write-Output $line
