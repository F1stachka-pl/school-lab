# Krok 5: kładzie do folderu „Witryna” starą ściągę z lekcji „Pierwsza strona” (podstawy HTML, CSS, JS)
# i otwiera ją w Edge, gdy uczeń jest zalogowany. Strony ucznia zostają bez zmian.
#HEAD
if (-not (Test-Path -LiteralPath $site)) { Write-Output 'brak folderu „Witryna”: najpierw Prepare'; return }
$old = Join-Path $site 'ściąga - podstawy.html'
Save-Text $old @'
<!DOCTYPE html>
<html lang="pl">
<head>
  <meta charset="utf-8">
  <title>Ściąga: HTML, CSS, JavaScript</title>
  <style>
    body { font-family: Segoe UI, sans-serif; max-width: 900px; margin: 30px auto; padding: 0 20px; color: #222; background: #fafaf7; }
    h1 { color: #c0392b; }
    h2 { margin-top: 36px; border-bottom: 2px solid #ddd; }
    .trzy { display: flex; gap: 16px; }
    .k { flex: 1; padding: 14px; border-radius: 10px; color: white; }
    .k h2 { border: none; margin: 0; }
    .html { background: #e67e22; } .css { background: #2980b9; } .js { background: #8e44ad; }
    table { border-collapse: collapse; width: 100%; }
    td { border: 1px solid #ccc; padding: 8px; vertical-align: top; }
    code, pre { background: #272822; color: #f8f8f2; border-radius: 6px; font-size: 15px; }
    code { padding: 2px 6px; } pre { padding: 12px; }
    td code { display: inline-block; padding: 6px 10px; white-space: nowrap; }
    button { font-size: 18px; padding: 8px 18px; cursor: pointer; }
  </style>
</head>
<body>
  <h1>Jak zbudowana jest strona internetowa</h1>
  <p>Strona to zwykły plik tekstowy z końcówką <b>.html</b>. Przeglądarka czyta ten tekst i rysuje z niego stronę.
     Każda strona korzysta z trzech języków:</p>
  <div class="trzy">
    <div class="k html"><h2>HTML</h2><p><b>Treść i struktura.</b> Mówi, co jest czym: nagłówek, akapit, obrazek, link.</p><p>Dom: ściany i pokoje.</p></div>
    <div class="k css"><h2>CSS</h2><p><b>Wygląd.</b> Kolory, czcionki, odstępy, układ.</p><p>Dom: farba i meble.</p></div>
    <div class="k js"><h2>JavaScript</h2><p><b>Działanie.</b> Przyciski, reakcje na kliknięcia.</p><p>Dom: prąd i włączniki.</p></div>
  </div>

  <h2>Znacznik (tag)</h2>
  <p>HTML oznacza fragmenty tekstu znacznikami w nawiasach &lt; &gt;. Większość ma początek i koniec, koniec ma ukośnik /:</p>
  <pre>&lt;h1&gt;To jest nagłówek&lt;/h1&gt;</pre>

  <h2>Podstawowe znaczniki</h2>
  <table>
    <tr><td><code>&lt;h1&gt;Tytuł&lt;/h1&gt;</code></td><td>Największy nagłówek. Mniejsze: h2, h3.</td></tr>
    <tr><td><code>&lt;p&gt;Tekst&lt;/p&gt;</code></td><td>Akapit tekstu.</td></tr>
    <tr><td><code>&lt;b&gt;ważne&lt;/b&gt;</code></td><td>Pogrubienie.</td></tr>
    <tr><td><code>&lt;ul&gt;<br>&nbsp; &lt;li&gt;mleko&lt;/li&gt;<br>&nbsp; &lt;li&gt;chleb&lt;/li&gt;<br>&lt;/ul&gt;</code></td><td>Lista z kropkami. Każdy punkt to li.</td></tr>
    <tr><td><code>&lt;img src="obrazek.jpg" alt="opis"&gt;</code></td><td>Obrazek. Nie ma znacznika końca. alt to opis obrazka dla osób niewidomych.</td></tr>
    <tr><td><code>&lt;a href="https://pl.wikipedia.org"&gt;Wikipedia&lt;/a&gt;</code></td><td>Link: po kliknięciu otwiera adres z href.</td></tr>
    <tr><td><code>&lt;button&gt;Kliknij&lt;/button&gt;</code></td><td>Przycisk.</td></tr>
  </table>

  <h2>Szkielet każdej strony</h2>
<pre>&lt;!DOCTYPE html&gt;
&lt;html&gt;
&lt;head&gt;
  &lt;meta charset="utf-8"&gt;
  &lt;title&gt;Tytuł na karcie przeglądarki&lt;/title&gt;
  &lt;style&gt;
    /* tu CSS */
  &lt;/style&gt;
&lt;/head&gt;
&lt;body&gt;
  &lt;h1&gt;Tu jest wszystko, co widać na stronie&lt;/h1&gt;
&lt;/body&gt;
&lt;/html&gt;</pre>
  <p><b>head</b>: informacje o stronie (niewidoczne). <b>body</b>: to, co widać.</p>

  <h2>CSS: kolory</h2>
<pre>body { background: lightyellow; }   /* kolor tła */
h1   { color: tomato; }             /* kolor tekstu nagłówka */
p    { font-size: 20px; }           /* wielkość liter */</pre>

  <h2>JavaScript: przycisk, który coś robi</h2>
<pre>&lt;button onclick="alert('Cześć!')"&gt;Kliknij&lt;/button&gt;</pre>
  <button onclick="alert('Cześć! To działa JavaScript.')">Kliknij mnie</button>

  <p style="margin-top: 36px"><i>Ta ściąga też jest stroną HTML. Otwórz ją w VS Code i zobacz, jak jest zbudowana.</i></p>
</body>
</html>
'@ $utf8
$msg = 'gotowe: ściąga - podstawy.html'
$on = [bool](Get-CimInstance Win32_Process -Filter "Name='explorer.exe'" | Where-Object { (Invoke-CimMethod -InputObject $_ -MethodName GetOwner).User -eq $st })
$edge = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if ($on -and $edge) {
  $grp = (New-Object Security.Principal.SecurityIdentifier 'S-1-5-32-545').Translate([Security.Principal.NTAccount]).Value
  $tn = 'labctl-witryna-stara'
  $ac = New-ScheduledTaskAction -Execute $edge -Argument "`"$old`""
  Register-ScheduledTask -TaskName $tn -Principal (New-ScheduledTaskPrincipal -GroupId $grp -RunLevel Limited) -Action $ac -Force | Out-Null
  Start-ScheduledTask -TaskName $tn
  Start-Sleep -Seconds 3
  & schtasks.exe /delete /tn $tn /f 2>&1 | Out-Null
  $msg += ', otwarta w Edge'
} elseif (-not $on) { $msg += ', uczeń niezalogowany' }
Write-Output $msg
