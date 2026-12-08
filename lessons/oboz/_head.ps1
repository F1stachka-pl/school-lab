$c = Get-Content 'C:\ProgramData\labctl\config.json' -Raw | ConvertFrom-Json
$st = if ($c.student) { [string]$c.student } else { 'student' }
$sid = (Get-LocalUser $st).SID.Value
$hp = (Get-CimInstance Win32_UserProfile -Filter "SID='$sid'").LocalPath
if (-not $hp) { throw "$st jeszcze nie logował się na tym komputerze" }
$desk = Join-Path $hp 'Desktop'
$mat = Join-Path $desk 'Materiały - obóz'                  # materiały od Prepare
$task = Join-Path $desk 'ZADANIE - obóz.txt'
$quiz = Join-Path $desk 'quiz - formaty.txt'
$bin = "C:\`$Recycle.Bin\$sid"
$state = 'C:\ProgramData\labctl-lesson\oboz.json'          # od Prepare: czas i odciski plików
$Plan = 'plan obozu.txt'
$Riddle = 'zagadka'                                         # PDF bez rozszerzenia
$Pack = @('śpiwór', 'latarka', 'kurtka przeciwdeszczowa', 'kubek', 'szczoteczka do zębów', 'mapa')
$Day = @('Pobudka', 'Śniadanie', 'Wędrówka', 'Obiad', 'Ognisko', 'Cisza nocna')
$Groups = [ordered]@{ 'Wilki' = @('Ania', 'Bartek'); 'Sowy' = @('Ola', 'Kuba') }
$Rules = @('Słuchamy opiekuna', 'Nie oddalamy się od grupy', 'Dbamy o przyrodę')
$Answers = @('A', 'B', 'C', 'A', 'B')                       # quiz, pytania 1–5
$Options = @(
  @(@('txt'), @('docx'), @('odt')),
  @(@('odt'), @('docx'), @('pdf')),
  @(@('txt'), @('pdf'), @('odt')),
  @(@('pdf'), @('txt'), @('rtf')),
  @(@('numerowana'), @('punktowana'), @('wielopoziomowa')))
$W = @{
  oboz = @('obóz', 'oboz', 'obozy', 'obuz', 'табір', 'camp')
  plan = @('plan obozu', 'plan', 'oboz', 'obóz', 'план', 'табір')
}
