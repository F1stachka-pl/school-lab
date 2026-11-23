# Krok 4: koniec lekcji. W sesji ucznia wyłącza wysoki kontrast i klawisze trwałe (tak jak
# przełącznik w Ustawieniach, więc wraca poprzedni motyw), przywraca wszystkie ustawienia z Start,
# zamyka Lupę i klawiaturę ekranową, usuwa KLIENT.txt i wylogowuje ucznia: reszta ustawień
# (filtr kolorów, rozmiar tekstu, dźwięk mono) działa dopiero po ponownym zalogowaniu.
#HEAD
$msg = @()
$sess = Student-Session
$udir = 'C:\ProgramData\labctl-user'
if ($sess -and (Test-Path "$udir\out")) {
  $done = "$udir\out\a11y-done.txt"
  Remove-Item $done -Force -ErrorAction SilentlyContinue
  $code = @'
Add-Type @"
using System; using System.Runtime.InteropServices;
public class LabA11y {
  [StructLayout(LayoutKind.Sequential)] public struct HC { public int cb; public int flags; public IntPtr scheme; }
  [StructLayout(LayoutKind.Sequential)] public struct SK { public int cb; public int flags; }
  [DllImport("user32.dll")] static extern bool SystemParametersInfo(int a, int b, ref HC c, int d);
  [DllImport("user32.dll")] static extern bool SystemParametersInfo(int a, int b, ref SK c, int d);
  public static void Off() {
    HC h = new HC(); h.cb = Marshal.SizeOf(h);
    if (SystemParametersInfo(0x42, h.cb, ref h, 0) && (h.flags & 1) != 0) { h.flags &= ~1; SystemParametersInfo(0x43, h.cb, ref h, 3); }
    SK s = new SK(); s.cb = Marshal.SizeOf(s);
    if (SystemParametersInfo(0x3A, s.cb, ref s, 0) && (s.flags & 1) != 0) { s.flags &= ~1; SystemParametersInfo(0x3B, s.cb, ref s, 3); }
  }
}
"@
[LabA11y]::Off()
Set-Content -LiteralPath 'C:\ProgramData\labctl-user\out\a11y-done.txt' -Value 'ok'
'@
  [IO.File]::WriteAllText("$udir\a11y-off.ps1", $code, [Text.Encoding]::ASCII)
  $tn = 'labctl-a11y-off'
  $pr = New-ScheduledTaskPrincipal -GroupId ((New-Object Security.Principal.SecurityIdentifier 'S-1-5-32-545').Translate([Security.Principal.NTAccount]).Value) -RunLevel Limited
  $ac = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$udir\a11y-off.ps1`""
  Register-ScheduledTask -TaskName $tn -Principal $pr -Action $ac -Force | Out-Null
  Start-ScheduledTask -TaskName $tn
  for ($i = 0; $i -lt 80 -and -not (Test-Path $done); $i++) { Start-Sleep -Milliseconds 250 }
  if (-not (Test-Path $done)) { $msg += 'uwaga: sesja ucznia nie odpowiedziała, wysoki kontrast mógł zostać' }
  # schtasks /f nigdy nie pyta (patrz lessons/backup/3-avaria.ps1).
  & schtasks.exe /end /tn $tn 2>&1 | Out-Null
  & schtasks.exe /delete /tn $tn /f 2>&1 | Out-Null
  Remove-Item "$udir\a11y-off.ps1", $done -Force -ErrorAction SilentlyContinue
  Start-Sleep -Seconds 3   # zmiana motywu po wyłączeniu kontrastu
}
Get-Process Magnify, osk -IncludeUserName -ErrorAction SilentlyContinue | Where-Object { $_.UserName -like "*\$st" } | Stop-Process -Force -ErrorAction SilentlyContinue

if (Test-Path $snapF) {
  Mount-Hive
  try {
    $n = 0
    # Najpierw do zmiennej: w PowerShell 5.1 ConvertFrom-Json oddaje całą tablicę jako jeden obiekt.
    $list = Get-Content $snapF -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($x in $list) {
      $p = "$R\$($x.k)"
      if ($x.kind) {
        if (-not (Test-Path -LiteralPath $p)) { New-Item -Path $p -Force | Out-Null }
        $v = $x.v
        if ($x.kind -eq 'Binary') { $v = [byte[]]@($x.v) } elseif ($x.kind -eq 'MultiString') { $v = [string[]]@($x.v) }
        New-ItemProperty -LiteralPath $p -Name $x.n -PropertyType $x.kind -Value $v -Force | Out-Null
      } else {
        Remove-ItemProperty -LiteralPath $p -Name $x.n -ErrorAction SilentlyContinue
      }
      $n++
    }
    $msg = @("przywrócono $n ustawień") + $msg
  } finally { Dismount-Hive }
  Remove-Item $snapF -Force
} else { $msg = @('brak zapisu z Start: ustawień nie przywracam') + $msg }
Remove-Item $stateF, $card -Force -ErrorAction SilentlyContinue
$sess = Student-Session
if ($sess) {
  # Nie logoff.exe: Windows 10 Home go nie ma.
  Add-Type -Namespace LabA11y -Name Wts -MemberDefinition '[DllImport("wtsapi32.dll", SetLastError = true)] public static extern bool WTSLogoffSession(IntPtr server, int session, bool wait);'
  if ([LabA11y.Wts]::WTSLogoffSession([IntPtr]::Zero, [int]$sess, $false)) { $msg += 'uczeń wylogowany' } else { $msg += 'uwaga: nie udało się wylogować ucznia, zrób to ręcznie' }
}
$msg | ForEach-Object { Write-Output $_ }
