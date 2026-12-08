$c = Get-Content 'C:\ProgramData\labctl\config.json' -Raw | ConvertFrom-Json
$st = if ($c.student) { [string]$c.student } else { 'student' }
$sid = (Get-LocalUser $st).SID.Value
$hp = (Get-CimInstance Win32_UserProfile -Filter "SID='$sid'").LocalPath
if (-not $hp) { throw "$st jeszcze nie logował się na tym komputerze" }
$desk = Join-Path $hp 'Desktop'
$site = Join-Path $desk 'Witryna'
$task = Join-Path $desk 'ZADANIE - witryna.txt'
$Pages = @('index.html', 'plan.html', 'kontakt.html')
# Ustawienia VS Code ucznia: Prepare zakłada je tylko, gdy ich nie było (znacznik), Clean Up je wtedy usuwa.
$vsSet = Join-Path $hp 'AppData\Roaming\Code\User\settings.json'
$mark = 'C:\ProgramData\labctl\witryna-settings.txt'
$Code = @("$env:ProgramFiles\Microsoft VS Code\Code.exe", (Join-Path $hp 'AppData\Local\Programs\Microsoft VS Code\Code.exe')) |
  Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
$utf8 = New-Object Text.UTF8Encoding $false
function Save-Text([string]$path, [string]$text, $enc) { [IO.File]::WriteAllText($path, ($text -replace "`r?`n", "`r`n"), $enc) }
# Ściąga z nowymi znacznikami i szkieletem witryny. Zapisują ją Prepare i Update Cheat Sheet.
function Save-Sciaga { Save-Text (Join-Path $site 'ściąga.html') @'
<!DOCTYPE html>
<html lang="pl">
<head>
  <meta charset="utf-8">
  <title>Ściąga: witryna</title>
  <style>
    body { font-family: Segoe UI, sans-serif; max-width: 900px; margin: 30px auto; padding: 0 20px; color: #222; background: #fafaf7; }
    h1 { color: #c0392b; }
    h2 { margin-top: 32px; border-bottom: 2px solid #ddd; }
    table { border-collapse: collapse; width: 100%; }
    td { border: 1px solid #ccc; padding: 8px; vertical-align: top; }
    code, pre { background: #272822; color: #f8f8f2; border-radius: 6px; font-size: 15px; }
    code { padding: 2px 6px; } pre { padding: 12px; }
    td code { display: inline-block; padding: 6px 10px; white-space: nowrap; }
    .demo table { width: auto; } .demo th, .demo td { border: 1px solid black; padding: 4px 10px; }
  </style>
</head>
<body>
  <h1>Witryna: kilka stron połączonych linkami</h1>

  <h2>Szkielet witryny</h2>
  <p>Folder <b>Witryna</b>:</p>
<pre>index.html     strona główna
plan.html      plan wycieczki
kontakt.html   kontakt
styl.css       wygląd wszystkich trzech stron
wawel.jpg  rynek.jpg  smok.jpg</pre>
  <p>Każda strona ma ten sam szkielet. Zmienia się tylko <b>title</b>, <b>h1</b> i treść. Przykład: <b>plan.html</b></p>
<pre>&lt;!DOCTYPE html&gt;
&lt;html lang="pl"&gt;
&lt;head&gt;
  &lt;meta charset="utf-8"&gt;
  &lt;title&gt;Plan wycieczki&lt;/title&gt;
  &lt;link rel="stylesheet" href="styl.css"&gt;
&lt;/head&gt;
&lt;body&gt;
  &lt;nav&gt;
    &lt;a href="index.html"&gt;Start&lt;/a&gt;
    &lt;a href="plan.html"&gt;Plan&lt;/a&gt;
    &lt;a href="kontakt.html"&gt;Kontakt&lt;/a&gt;
  &lt;/nav&gt;

  &lt;h1&gt;Plan wycieczki&lt;/h1&gt;

  &lt;!-- tu treść tej strony --&gt;
&lt;/body&gt;
&lt;/html&gt;</pre>

  <h2>Linki</h2>
  <table>
    <tr><td><code>&lt;a href="plan.html"&gt;Plan&lt;/a&gt;</code></td><td>Link do innej strony w tym samym folderze.</td></tr>
    <tr><td><code>&lt;a href="https://..." target="_blank"&gt;...&lt;/a&gt;</code></td><td>Link otwiera się w nowej karcie.</td></tr>
    <tr><td><code>&lt;a href="mailto:adres@..."&gt;Napisz&lt;/a&gt;</code></td><td>Kliknięcie otwiera nowy e-mail na ten adres.</td></tr>
    <tr><td><code>&lt;a href="#dzien1"&gt;Dzień 1&lt;/a&gt;</code><br><code>&lt;tr id="dzien1"&gt;</code></td><td>Kotwica: link przenosi do elementu z tym id na tej samej stronie.</td></tr>
    <tr><td><code>&lt;a href="wawel.jpg"&gt;&lt;img src="wawel.jpg" alt="Wawel"&gt;&lt;/a&gt;</code></td><td>Zdjęcie, które jest linkiem.</td></tr>
  </table>

  <h2>Tabela</h2>
<pre>&lt;table&gt;
  &lt;tr&gt; &lt;th&gt;Dzień&lt;/th&gt;   &lt;th&gt;Godzina&lt;/th&gt; &lt;/tr&gt;
  &lt;tr&gt; &lt;td&gt;Dzień 1&lt;/td&gt; &lt;td&gt;7:00&lt;/td&gt;    &lt;/tr&gt;
&lt;/table&gt;</pre>
  <p><b>tr</b>: wiersz. <b>th</b>: komórka nagłówka. <b>td</b>: zwykła komórka.</p>
  <div class="demo"><table><tr><th>Dzień</th><th>Godzina</th></tr><tr><td>Dzień 1</td><td>7:00</td></tr></table></div>

  <h2>Lista numerowana</h2>
<pre>&lt;ol&gt;
  &lt;li&gt;legitymacja&lt;/li&gt;
  &lt;li&gt;wygodne buty&lt;/li&gt;
&lt;/ol&gt;</pre>

  <h2>Wspólny plik CSS</h2>
  <p>W <b>&lt;head&gt;</b> każdej strony:</p>
<pre>&lt;link rel="stylesheet" href="styl.css"&gt;</pre>
  <p>W pliku <b>styl.css</b>:</p>
<pre>table, th, td { border: 1px solid black; }   /* ramki */
table { border-collapse: collapse; }         /* pojedyncze linie */</pre>
</body>
</html>
'@ $utf8 }
