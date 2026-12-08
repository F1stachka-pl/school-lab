$c = Get-Content 'C:\ProgramData\labctl\config.json' -Raw | ConvertFrom-Json
$st = if ($c.student) { [string]$c.student } else { 'student' }
$sid = (Get-LocalUser $st).SID.Value
$hp = (Get-CimInstance Win32_UserProfile -Filter "SID='$sid'").LocalPath
if (-not $hp) { throw "$st jeszcze nie logował się na tym komputerze" }
$desk = Join-Path $hp 'Desktop'
$mat = Join-Path $desk 'Materiały - serwis'
$lic = Join-Path $mat 'Licencje'
$task = Join-Path $desk 'ZADANIE - serwis.txt'
$report = Join-Path $desk 'raport - serwis.txt'
$quiz = Join-Path $desk 'quiz - oprogramowanie.txt'
$state = 'C:\ProgramData\labctl-lesson\serwis.json'
$R = "Registry::HKEY_USERS\$sid"
$App = Join-Path $hp 'AppData\Local\Super Pasek'                       # „niepotrzebny program”
$AppKey = "$R\Software\Microsoft\Windows\CurrentVersion\Uninstall\SuperPasek"
$AppLnk = Join-Path $desk 'Super Pasek - szukaj!.lnk'
$AppMenu = Join-Path $hp 'AppData\Roaming\Microsoft\Windows\Start Menu\Programs\Super Pasek.lnk'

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
function Text-Scale { try { [int](Get-ItemProperty -LiteralPath "$R\Software\Microsoft\Accessibility" -Name TextScaleFactor -ErrorAction Stop).TextScaleFactor } catch { 100 } }

# Licencje: nazwa programu, rodzaj (klucz z $Kinds), tekst licencji.
$Licenses = @(
  @('PhotoMax Pro', 'shareware', 'Możesz używać programu bez opłat przez 30 dni. Po 30 dniach program przestanie działać, dopóki nie kupisz klucza licencyjnego (99 zł).'),
  @('OpenPaint', 'open', 'Program jest udostępniony na licencji GNU GPL. Możesz go używać, kopiować i rozdawać za darmo. Kod źródłowy jest publiczny: możesz go zmieniać, jeśli Twoja wersja też będzie miała otwarty kod.'),
  @('FreeZip Lite', 'freeware', 'Program jest bezpłatny do użytku domowego i w szkole, bez limitu czasu. Nie wolno go sprzedawać ani zmieniać. Kod źródłowy nie jest udostępniony.'),
  @('Biuro Office 2026', 'commercial', 'Licencja na jeden komputer. Cena: 449 zł. Nie wolno kopiować programu ani instalować go na innych komputerach. Kod źródłowy jest tajemnicą firmy.'))
# Słowa rodzajów licencji (polskie, angielskie, ukraińskie, rosyjskie; początki słów).
$Kinds = [ordered]@{
  open       = @('open', 'opensource', 'otwart', 'wolne', 'wolny', 'gpl', 'zrodl', 'vidkryt', 'otkryt', 'vilna', 'vilne', 'vilny')
  shareware  = @('umovnobezkosht', 'uslovnobesplat', 'shareware', 'sharewar', 'trial', 'probn', 'demo', 'testow', 'umovno', 'uslovno', 'shervar')
  freeware   = @('freeware', 'freewar', 'free', 'darmow', 'bezplat', 'bezkosht', 'besplat', 'friver')
  commercial = @('komerc', 'komerz', 'komerts', 'kommerch', 'komerch', 'commerc', 'platn', 'proprietar', 'wlasnosc', 'kupn', 'kupow')
}
$Galaxy = 'Gra Galaxy 3D wymaga: Windows 10 lub 11, system 64-bitowy, co najmniej 8 GB pamięci RAM.'
$Answers = @('A', 'B', 'C', 'A', 'B', 'A', 'B', 'C')                  # quiz, pytania 1–8
$Options = @(
  @(@('sterownik'), @('antywirus'), @('edytor')),
  @(@('użytkowe'), @('operacyjne'), @('sterowniki')),
  @(@('30 dni'), @('jednym komputerze'), @('zmieniać kod')),
  @(@('jakiś czas'), @('zawsze jest darmowy'), @('częścią Windows')),
  @(@('skrótu'), @('Aplikacje'), @('Kosz')),
  @(@('sprzętem'), @('najnowszy'), @('darmowy')),
  @(@('tylko komputer'), @('ludzie'), @('strona')),
  @(@('gry'), @('sterowniki'), @('dostępu')))

# Prawda o tym komputerze, z którą Check porównuje raport.
function Truth {
  $os = Get-CimInstance Win32_OperatingSystem
  $cv = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
  $inst = [double](@(Get-CimInstance Win32_PhysicalMemory | Measure-Object Capacity -Sum)[0].Sum)
  $gpus = @(Get-CimInstance Win32_VideoController | Where-Object { $_.Name -and $_.Name -notmatch 'Basic Display|Remote|Virtual|Mirror|Parsec|Citrix' })
  $nets = @()
  try { $nets = @(Get-NetAdapter -Physical -ErrorAction Stop | ForEach-Object { $_.InterfaceDescription }) } catch { }
  if (-not $nets.Count) { $nets = @(Get-CimInstance Win32_NetworkAdapter -Filter 'PhysicalAdapter=True' | ForEach-Object { $_.Name }) }
  $ramGB = $inst / 1GB
  $usable = [double]$os.TotalVisibleMemorySize / 1MB
  $is64 = [Environment]::Is64BitOperatingSystem
  [pscustomobject]@{
    Name    = $env:COMPUTERNAME
    Caption = [string]$os.Caption
    Version = @([string]$cv.DisplayVersion, [string]$cv.ReleaseId, [string]$cv.CurrentBuild) | Where-Object { $_ }
    Build   = [string]$cv.CurrentBuild
    Is64    = $is64
    RamGB   = $ramGB
    Usable  = $usable
    Gpus    = @($gpus | ForEach-Object { $_.Name })
    Drivers = @($gpus | ForEach-Object { [string]$_.DriverVersion } | Where-Object { $_ })
    Nets    = @($nets | Where-Object { $_ })
    Galaxy  = $is64 -and ([math]::Max($ramGB, $usable) -ge 7.5) -and ($os.Caption -match 'Windows (10|11)')
  }
}
