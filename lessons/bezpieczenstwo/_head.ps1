$c = Get-Content 'C:\ProgramData\labctl\config.json' -Raw | ConvertFrom-Json
$st = if ($c.student) { [string]$c.student } else { 'student' }
$sid = (Get-LocalUser $st).SID.Value
$hp = (Get-CimInstance Win32_UserProfile -Filter "SID='$sid'").LocalPath
if (-not $hp) { throw "$st jeszcze nie logował się na tym komputerze" }
$desk = Join-Path $hp 'Desktop'
$docs = Join-Path $hp 'Documents'
$down = Join-Path $hp 'Downloads'
$task = Join-Path $desk 'ZADANIE - bezpieczeństwo.txt'
$pass = Join-Path $desk 'hasła.txt'
$inv = Join-Path $down 'faktura_listopad.pdf.exe'
$spy = Join-Path $docs 'SysCache'
$odt = Join-Path $desk 'dane uczniów.odt'
$noteDir = Join-Path $hp 'AppData\Roaming\SystemUpdate'
$note = Join-Path $noteDir 'UWAGA.txt'
$RunName = 'SystemUpdate'
$RunKey = 'Software\Microsoft\Windows\CurrentVersion\Run'
$ApprKey = 'Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run'
$AdvKey = 'Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
$snapF = 'C:\ProgramData\labctl\sec-snapshot.json'
$bin = "C:\`$Recycle.Bin\$sid"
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
# Bez wielkich liter i polskich znaków: „Hasła” = „hasla”.
function Norm([string]$s) { (($s.Trim().ToLower() -replace 'ł', 'l').Normalize([Text.NormalizationForm]::FormD) -replace '\p{Mn}', '') }
# Kosz ucznia: pary $I (skąd usunięto) + $R (treść). Zwraca obiekty z oryginalną ścieżką.
function Bin-Items {
  foreach ($i in @(Get-ChildItem -LiteralPath $bin -Filter '$I*' -Force -ErrorAction SilentlyContinue)) {
    try { $b = [IO.File]::ReadAllBytes($i.FullName); $len = [BitConverter]::ToInt32($b, 24); $p = [Text.Encoding]::Unicode.GetString($b, 28, ($len - 1) * 2) } catch { continue }
    [pscustomobject]@{ I = $i.FullName; R = Join-Path $bin ('$R' + $i.Name.Substring(2)); Path = $p }
  }
}
# Pliki z lekcji w Koszu: hasła, faktura, SysCache, dane uczniów.
function Ours-InBin($x) {
  $leaf = Norm (Split-Path $x.Path -Leaf)
  $leaf -eq 'hasla.txt' -or $leaf -like 'faktura_listopad*' -or $leaf -eq 'syscache' -or $leaf -like 'dane uczniow*' -or $x.Path.StartsWith($spy + '\')
}
# Pliki „dane uczniów” na pulpicie i w Dokumentach (bez plików blokady LibreOffice).
function Data-Files {
  @(foreach ($d in $desk, $docs) { Get-ChildItem -LiteralPath $d -File -Force -ErrorAction SilentlyContinue }) |
    Where-Object { (Norm $_.Name) -like 'dane uczniow*' }
}
