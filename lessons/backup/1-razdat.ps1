# Lekcja „Kopie zapasowe”, krok 1: wyłącza historię schowka i zapamiętuje początek lekcji.
# Kroki 2 i 3 liczą wszystko, co uczeń utworzył lub zmienił od tej chwili.
# protect.txt można wysłać przed lub po tym kroku (najlepiej po).
#HEAD
# Bez historii schowka (Win+V): schowek nie może przechować pracy przez „awarię”.
& reg.exe add 'HKLM\SOFTWARE\Policies\Microsoft\Windows\System' /v AllowClipboardHistory /t REG_DWORD /d 0 /f | Out-Null
$now = (Get-Date).ToUniversalTime()
[IO.File]::WriteAllText($sf, [string]$now.Ticks)
$msg = "gotowe: start $((Get-Date).ToString('HH:mm'))"
$f = Join-Path $hp "Desktop\$Lesson.txt"
if (Test-Path -LiteralPath $f) {
  (Get-Item -LiteralPath $f).CreationTimeUtc = $now; (Get-Item -LiteralPath $f).LastWriteTimeUtc = $now
  $msg += ", $f jest"
} else { $msg += ". Wyślij $Lesson.txt (Send File)" }
Write-Output $msg
$old = @(Get-ChildItem -LiteralPath 'C:\ProgramData\labctl\lesson-trash' -Directory -ErrorAction SilentlyContinue)
if ($old.Count) { Write-Output "uwaga: są pliki zabrane przez poprzednią awarię ($($old.Count)x). Krok „Restore” je przywróci." }
