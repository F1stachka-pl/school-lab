# Lekcja „Obóz” (6 klasa, „Formaty dokumentów tekstowych. Listy w dokumentach tekstowych”), krok 1:
# tworzy na pulpicie ucznia folder Materiały - obóz (plan obozu.txt bez list, zagadka: PDF bez
# rozszerzenia), plik z zadaniem i quiz. Poprzednie materiały, folder Obóz i quiz zastępuje.
#HEAD
#LIB
$old = @(Get-ChildItem -LiteralPath $desk -Directory -Force -ErrorAction SilentlyContinue | Where-Object { Like $_.Name $W.oboz } | ForEach-Object { $_.FullName })
foreach ($p in @($mat, $quiz) + $old) {
  if ($p -and (Test-Path -LiteralPath $p)) { Remove-Item -LiteralPath $p -Recurse -Force }
}
[void][IO.Directory]::CreateDirectory($mat)
$utf8 = New-Object Text.UTF8Encoding $true
function New-Text([string]$path, [string]$text) { [IO.File]::WriteAllText($path, $text.Replace("`r`n", "`n").Replace("`n", "`r`n"), $utf8) }

$g = @(); foreach ($k in $Groups.Keys) { $g += $k; $g += $Groups[$k] }
New-Text (Join-Path $mat $Plan) (@('PLAN OBOZU', '', 'Co zabrać:') + $Pack + @('', 'Plan dnia:') + $Day + @('', 'Grupy:') + $g + @('', 'Zasady:') + $Rules -join "`n")

# Zagadka: mały PDF bez rozszerzenia. Notatnik pokazuje na początku „%PDF”.
$objs = @(
  '<< /Type /Catalog /Pages 2 0 R >>',
  '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
  '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Contents 4 0 R /Resources << /Font << /F1 5 0 R >> >> >>',
  '',
  '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>')
$stream = 'BT /F1 36 Tf 120 600 Td (Brawo! To jest PDF.) Tj ET'
$objs[3] = "<< /Length $($stream.Length) >>`nstream`n$stream`nendstream"
$sb = New-Object Text.StringBuilder "%PDF-1.4`n"
$offs = @()
for ($i = 0; $i -lt $objs.Count; $i++) { $offs += $sb.Length; [void]$sb.Append("$($i + 1) 0 obj`n$($objs[$i])`nendobj`n") }
$xref = $sb.Length
[void]$sb.Append("xref`n0 $($objs.Count + 1)`n0000000000 65535 f `n")
foreach ($o in $offs) { [void]$sb.Append($o.ToString('0000000000') + " 00000 n `n") }
[void]$sb.Append("trailer`n<< /Size $($objs.Count + 1) /Root 1 0 R >>`nstartxref`n$xref`n%%EOF`n")
[IO.File]::WriteAllText((Join-Path $mat $Riddle), $sb.ToString(), [Text.Encoding]::ASCII)

New-Text $task @"
OBÓZ

1. Na pulpicie utwórz folder Obóz.
2. Otwórz plan obozu.txt (Materiały - obóz) w programie LibreOffice Writer.
   Zapisz go w folderze Obóz w formacie ODT.
3. „Co zabrać”: zrób listę punktowaną.
4. „Plan dnia”: zrób listę numerowaną (1, 2, 3).
5. „Zasady”: zrób listę numerowaną literami (a, b, c).
6. „Grupy”: zrób listę wielopoziomową: imiona dzieci pod nazwą grupy.
7. Zapisz plan także w formacie Word (DOCX).
8. Zapisz plan także jako PDF.
9. Plik zagadka nie ma rozszerzenia. Sprawdź, co to za plik, i dopisz właściwe rozszerzenie.
10. Odpowiedz na pytania w pliku quiz - formaty na pulpicie.
"@
New-Text $quiz @"
QUIZ: FORMATY
Wpisz literę po słowie Odpowiedź. Zapisz plik.

1. Który format nie zapisuje pogrubienia ani kolorów?
   A) TXT     B) DOCX     C) ODT
   Odpowiedź:

2. Jakie rozszerzenie mają dokumenty programu Word?
   A) .odt     B) .docx     C) .pdf
   Odpowiedź:

3. W jakim formacie zapisuje LibreOffice Writer, jeśli niczego nie zmienisz?
   A) .txt     B) .pdf     C) .odt
   Odpowiedź:

4. Który format wygląda tak samo na każdym komputerze i jest dobry do druku?
   A) PDF     B) TXT     C) RTF
   Odpowiedź:

5. Lista z kropką przed każdym wierszem to lista:
   A) numerowana     B) punktowana     C) wielopoziomowa
   Odpowiedź:
"@
[void][IO.Directory]::CreateDirectory((Split-Path $state))
@{ t = (Get-Date).ToUniversalTime().ToString('o'); plan = (Sha (Join-Path $mat $Plan)); riddle = (Sha (Join-Path $mat $Riddle)) } |
  ConvertTo-Json | Set-Content -LiteralPath $state -Encoding UTF8
Write-Output "gotowe: Materiały - obóz (plan, zagadka), zadanie i quiz na pulpicie"
