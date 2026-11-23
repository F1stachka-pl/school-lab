$c = Get-Content 'C:\ProgramData\labctl\config.json' -Raw | ConvertFrom-Json
$st = if ($c.student) { [string]$c.student } else { 'student' }
$sid = (Get-LocalUser $st).SID.Value
$hp = (Get-CimInstance Win32_UserProfile -Filter "SID='$sid'").LocalPath
if (-not $hp) { throw "$st jeszcze nie logował się na tym komputerze" }
$desk = Join-Path $hp 'Desktop'
$card = Join-Path $desk 'KLIENT.txt'
$stateF = 'C:\ProgramData\labctl\a11y-state.json'
$snapF = 'C:\ProgramData\labctl\a11y-snapshot.json'
$R = "Registry::HKEY_USERS\$sid"

# Rejestr ucznia: gdy uczeń jest zalogowany, jest już w HKEY_USERS; gdy nie, wczytujemy NTUSER.DAT.
$hive = @{ mounted = $false }
function Mount-Hive {
  if (Test-Path -LiteralPath $R) { return }
  & reg.exe load "HKU\$sid" (Join-Path $hp 'NTUSER.DAT') 2>&1 | Out-Null
  if ($LASTEXITCODE) { throw 'nie da się wczytać rejestru ucznia' }
  $hive.mounted = $true
}
function Dismount-Hive {
  if (-not $hive.mounted) { return }
  [gc]::Collect(); Start-Sleep -Seconds 1
  & reg.exe unload "HKU\$sid" 2>&1 | Out-Null
  $hive.mounted = $false
}
function Val([string]$key, [string]$name) {
  try { (Get-ItemProperty -LiteralPath "$R\$key" -Name $name -ErrorAction Stop).$name } catch { $null }
}
function Num($v, [int64]$def) { if ($null -eq $v -or "$v" -eq '') { $def } else { [int64]"$v" } }
function Running([string]$name) {
  [bool](Get-Process -Name $name -IncludeUserName -ErrorAction SilentlyContinue | Where-Object { $_.UserName -like "*\$st" })
}
# Sesja ucznia (explorer.exe ucznia) albo $null.
function Student-Session {
  foreach ($p in @(Get-CimInstance Win32_Process -Filter "Name='explorer.exe'")) {
    if ((Invoke-CimMethod -InputObject $p -MethodName GetOwner).User -eq $st) { return $p.SessionId }
  }
}

# Ustawienia zapisywane na Start i przywracane przez Reset.
$Settings = @(
  @('Software\Microsoft\Accessibility', 'TextScaleFactor'),
  @('Software\Microsoft\Accessibility', 'CursorSize'),
  @('Control Panel\Cursors', 'CursorBaseSize'),
  @('Software\Microsoft\ColorFiltering', 'Active'),
  @('Software\Microsoft\ColorFiltering', 'FilterType'),
  @('Software\Microsoft\ColorFiltering', 'HotkeyEnabled'),
  @('Software\Microsoft\Windows\CurrentVersion\Themes\Personalize', 'AppsUseLightTheme'),
  @('Software\Microsoft\Windows\CurrentVersion\Themes\Personalize', 'SystemUsesLightTheme'),
  @('Control Panel\Accessibility', 'DynamicScrollbars'),
  @('Control Panel\Accessibility', 'MessageDuration'),
  @('Control Panel\Accessibility\HighContrast', 'Flags'),
  @('Control Panel\Accessibility\StickyKeys', 'Flags'),
  @('Control Panel\Accessibility\SoundSentry', 'Flags'),
  @('Control Panel\Accessibility\SoundSentry', 'WindowsEffect'),
  @('Control Panel\Desktop', 'CaretWidth'),
  @('Software\Microsoft\Multimedia\Audio', 'AccessibilityMonoMixState')
)

# Klienci. Każdy komputer zaczyna od innego (pc-01 od 1., pc-02 od 2., ...), potem po kolei.
$Cases = @(
  @{ name = 'Pani Ania, 72 lata'; text = @'
Dzień dobry! Mam 72 lata i słabo widzę.
Litery na ekranie są dla mnie za małe: potrzebuję co najmniej półtora raza większych.
Strzałkę myszy ciągle gubię, bo jest za mała.
Czasem chcę coś mocno przybliżyć, jak przez lupę.
'@; checks = [ordered]@{
    'większy tekst (min. 150%)' = { (Num (Val 'Software\Microsoft\Accessibility' 'TextScaleFactor') 100) -ge 150 }
    'większy wskaźnik myszy'    = { (Num (Val 'Software\Microsoft\Accessibility' 'CursorSize') 1) -ge 2 -or (Num (Val 'Control Panel\Cursors' 'CursorBaseSize') 32) -ge 48 }
    'Lupa włączona'             = { Running 'Magnify' }
  } },
  @{ name = 'Kuba, 14 lat'; text = @'
Cześć! Jestem daltonistą: czerwony i zielony wyglądają dla mnie prawie tak samo.
Chcę, żeby komputer pokazywał kolory tak, żebym je odróżniał.
I chcę to szybko włączać i wyłączać skrótem klawiszowym.
'@; checks = [ordered]@{
    'filtr kolorów dla daltonistów' = { (Num (Val 'Software\Microsoft\ColorFiltering' 'Active') 0) -eq 1 -and @(3, 4) -contains (Num (Val 'Software\Microsoft\ColorFiltering' 'FilterType') 0) }
    'skrót Win+Ctrl+C'              = { (Num (Val 'Software\Microsoft\ColorFiltering' 'HotkeyEnabled') 0) -eq 1 }
  } },
  @{ name = 'Pan Marek, 45 lat'; text = @'
Dzień dobry! Pracuję do późna wieczorem.
Jasny, biały ekran męczy mi oczy: chcę ciemny Windows i ciemne aplikacje.
Denerwuje mnie też, że paski przewijania same znikają.
'@; checks = [ordered]@{
    'ciemny Windows'                   = { (Num (Val 'Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' 'SystemUsesLightTheme') 1) -eq 0 }
    'ciemne aplikacje'                 = { (Num (Val 'Software\Microsoft\Windows\CurrentVersion\Themes\Personalize' 'AppsUseLightTheme') 1) -eq 0 }
    'paski przewijania zawsze widoczne' = { (Num (Val 'Control Panel\Accessibility' 'DynamicScrollbars') 1) -eq 0 }
  } },
  @{ name = 'Pani Halina, 80 lat'; text = @'
Dzień dobry! Mam bardzo słaby wzrok.
Widzę tylko mocne kontrasty, na przykład jasne litery na czarnym tle.
Kiedy piszę, nie widzę cienkiej migającej kreski, w której pojawi się litera.
Potrzebuję, żeby ta kreska była dużo grubsza.
'@; checks = [ordered]@{
    'wysoki kontrast'         = { ((Num (Val 'Control Panel\Accessibility\HighContrast' 'Flags') 0) -band 1) -eq 1 }
    'grubszy kursor tekstowy' = { (Num (Val 'Control Panel\Desktop' 'CaretWidth') 1) -ge 3 }
  } },
  @{ name = 'Ola, 13 lat'; text = @'
Cześć! Złamałam rękę i piszę tylko jedną.
Nie dam rady nacisnąć naraz dwóch klawiszy, na przykład Ctrl+C albo Shift i litery.
Czasem wolę klikać litery myszą na ekranie.
'@; checks = [ordered]@{
    'klawisze trwałe'               = { ((Num (Val 'Control Panel\Accessibility\StickyKeys' 'Flags') 0) -band 1) -eq 1 }
    'klawiatura ekranowa włączona' = { Running 'osk' }
  } },
  @{ name = 'Zosia, 15 lat'; text = @'
Cześć! Słyszę tylko na jedno ucho, więc w słuchawkach dźwięk z jednej strony mi ucieka.
Nie słyszę dźwięków powiadomień, chcę je widzieć na ekranie.
A powiadomienia znikają, zanim zdążę je przeczytać: chcę je widzieć co najmniej pół minuty.
'@; checks = [ordered]@{
    'dźwięk mono'                   = { (Num (Val 'Software\Microsoft\Multimedia\Audio' 'AccessibilityMonoMixState') 0) -eq 1 }
    'alerty dźwiękowe na ekranie'   = { ((Num (Val 'Control Panel\Accessibility\SoundSentry' 'Flags') 0) -band 1) -eq 1 }
    'powiadomienia dłużej (min. 30 s)' = { (Num (Val 'Control Panel\Accessibility' 'MessageDuration') 5) -ge 30 }
  } }
)

function Test-Case([int]$i) {
  $ok = @(); $miss = @()
  foreach ($k in $Cases[$i].checks.Keys) { if (& $Cases[$i].checks[$k]) { $ok += $k } else { $miss += $k } }
  @{ ok = $ok; miss = $miss }
}
# -Encoding UTF8: bez tego PowerShell 5.1 czyta plik jako ANSI i psuje polskie litery w nazwach ustawień.
function Load-State { if (Test-Path $stateF) { Get-Content $stateF -Raw -Encoding UTF8 | ConvertFrom-Json } }
function Save-State($s) { [IO.File]::WriteAllText($stateF, ($s | ConvertTo-Json -Depth 5)) }
function Case-Of($s) { ([int]$s.first + [int]$s.round) % $Cases.Count }
# Ustawienia innych klientów, które są włączone, a na Start nie były.
function Leftovers($s, [int]$cur) {
  $out = @()
  for ($i = 0; $i -lt $Cases.Count; $i++) {
    if ($i -eq $cur) { continue }
    foreach ($k in (Test-Case $i).ok) { if (@($s.base) -notcontains "$i|$k") { $out += $k } }
  }
  $out
}
function Write-Card($s) {
  $i = Case-Of $s
  $txt = "KLIENT $([int]$s.round + 1) z $($Cases.Count): $($Cases[$i].name)`r`n`r`n" + ($Cases[$i].text -replace "`r?`n", "`r`n") + @'


----------------------------------------------------------------
Twoje zadanie: ustaw komputer tak, żeby temu klientowi pracowało się wygodnie.
Szukaj w: Ustawienia, Ułatwienia dostępu (skrót Win+U).

Zanim zaczniesz: wyłącz wszystko, co ustawiłeś dla poprzedniego klienta.
'@
  [IO.File]::WriteAllText($card, ($txt -replace "(?<!`r)`n", "`r`n"), (New-Object Text.UTF8Encoding $true))
}
