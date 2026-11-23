# optimize.ps1 - cleans up a classroom Windows 10 PC. Runs as an administrator from
# bootstrap.ps1. Safe to run again.
#   - removes preinstalled games, Xbox, ads and other apps a classroom does not need;
#   - turns off telemetry, tips, ads, web search in Start, Cortana, News and Interests, OneDrive;
#   - disables background services that only cost memory and disk;
#   - power settings for a PC that must stay reachable from the panel;
#   - deletes temporary files and starts a background Windows component cleanup.
# Kept on purpose: Microsoft Store (app updates; students are blocked by the install
# lock), Edge, Calculator, Photos, Camera, Snip & Sketch, Sticky Notes, Sound Recorder.
# ASCII only: Windows PowerShell 5.1 reads files without a BOM in the legacy code page.
param([string]$Student = 'student')
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'

function Step([string]$t) { Write-Host "==> $t" -ForegroundColor Cyan }

# reg.exe instead of the registry provider: it never replaces an existing key and keeps
# no open handles, so a loaded user hive can be unloaded afterwards.
function Set-Reg([string]$key, [string]$name, $value, [string]$type = 'REG_DWORD') {
  & reg.exe add $key /v $name /t $type /d $value /f | Out-Null
  if ($LASTEXITCODE -ne 0) { Write-Host "  could not set $key\$name" }
}

function Invoke-Section([string]$title, [scriptblock]$body) {
  Step $title
  try { & $body } catch { Write-Host "  skipped: $($_.Exception.Message)" -ForegroundColor Yellow }
}

# Name patterns of Appx packages to remove (Get-AppxPackage Name, wildcards allowed).
$RemoveApps = @(
  # Microsoft games, Xbox and gaming overlays
  'Microsoft.MicrosoftSolitaireCollection', 'Microsoft.MicrosoftMahjong', 'Microsoft.MicrosoftJigsaw',
  'Microsoft.MicrosoftSudoku', 'Microsoft.MinecraftUWP', 'Microsoft.GamingApp', 'Microsoft.XboxApp',
  'Microsoft.Xbox.TCUI', 'Microsoft.XboxGameOverlay', 'Microsoft.XboxGamingOverlay',
  'Microsoft.XboxSpeechToTextOverlay', 'Microsoft.XboxIdentityProvider', 'Microsoft.XboxGameCallableUI',
  # Microsoft apps a classroom does not need
  'Microsoft.BingNews', 'Microsoft.BingWeather', 'Microsoft.BingFinance', 'Microsoft.BingSports',
  'Microsoft.GetHelp', 'Microsoft.Getstarted', 'Microsoft.Messaging', 'Microsoft.Microsoft3DViewer',
  'Microsoft.MicrosoftOfficeHub', 'Microsoft.MixedReality.Portal', 'Microsoft.MSPaint', 'Microsoft.Office.OneNote',
  'Microsoft.OneConnect', 'Microsoft.People', 'Microsoft.Print3D', 'Microsoft.SkypeApp', 'Microsoft.Wallet',
  'Microsoft.WindowsFeedbackHub', 'Microsoft.WindowsMaps', 'Microsoft.windowscommunicationsapps',
  'Microsoft.YourPhone', 'Microsoft.ZuneMusic', 'Microsoft.ZuneVideo', 'Microsoft.549981C3F5F10',
  'Microsoft.Todos', 'Microsoft.PowerAutomateDesktop', 'Microsoft.Office.Sway', 'MicrosoftTeams', 'MSTeams',
  'Microsoft.OutlookForWindows', 'Microsoft.Copilot', 'Microsoft.WindowsAlarms', 'Microsoft.BingSearch',
  'MicrosoftCorporationII.MicrosoftFamily', 'Microsoft.Windows.DevHome', 'MicrosoftCorporationII.QuickAssist',
  # Sponsored apps and games that Windows 10 installs by itself
  '*CandyCrush*', '*BubbleWitch*', '*MarchofEmpires*', '*king.com*', '*Asphalt*', '*FarmVille*',
  '*HiddenCity*', '*RoyalRevolt*', '*DisneyMagicKingdoms*', '*Gameloft*', '*G5Entertainment*',
  '*Spotify*', '*Netflix*', '*Disney*', '*Facebook*', '*Twitter*', '*Instagram*', '*TikTok*', '*Hulu*',
  '*PandoraMedia*', '*Flipboard*', '*Shazam*', '*Duolingo*', '*EclipseManager*', '*ActiproSoftware*',
  '*AdobePhotoshopExpress*', '*PicsArt*', '*Plex*', '*Wunderlist*', '*DrawboardPDF*', '*LinkedIn*',
  '*AmazonVideo*', '*SlingTV*', '*Viber*', '*CyberLinkMediaSuite*', '*Fitbit*', '*Clipchamp*'
)

Invoke-Section 'Remove games, Xbox and preinstalled apps' {
  $installed = @(Get-AppxPackage -AllUsers)
  $provisioned = @(Get-AppxProvisionedPackage -Online)
  foreach ($pattern in $RemoveApps) {
    foreach ($pkg in @($installed | Where-Object { $_.Name -like $pattern -and -not $_.NonRemovable })) {
      try {
        Remove-AppxPackage -Package $pkg.PackageFullName -AllUsers
        Write-Host "  removed $($pkg.Name)"
      } catch {
        # -AllUsers fails on some Windows 10 builds: remove it for each user separately.
        $why = ($_.Exception.Message -split "`n")[0]
        $left = 0
        foreach ($u in @($pkg.PackageUserInformation)) {
          try { Remove-AppxPackage -Package $pkg.PackageFullName -User $u.UserSecurityId.Sid } catch { $left++ }
        }
        if ($left) { Write-Host "  could not remove $($pkg.Name): $why" -ForegroundColor Yellow }
        else { Write-Host "  removed $($pkg.Name) (per user)" }
      }
    }
    # Provisioned copies come back for every new user, the student included.
    foreach ($pkg in @($provisioned | Where-Object { $_.DisplayName -like $pattern })) {
      try { Remove-AppxProvisionedPackage -Online -PackageName $pkg.PackageName | Out-Null } catch { }
    }
  }
}

Invoke-Section 'Telemetry, ads, tips, Cortana, web search, News and Interests' {
  $p = 'HKLM\SOFTWARE\Policies\Microsoft\Windows'
  Set-Reg "$p\DataCollection" AllowTelemetry 0
  Set-Reg "$p\DataCollection" DoNotShowFeedbackNotifications 1
  Set-Reg "$p\AdvertisingInfo" DisabledByGroupPolicy 1
  Set-Reg "$p\CloudContent" DisableWindowsConsumerFeatures 1
  Set-Reg "$p\CloudContent" DisableSoftLanding 1
  Set-Reg "$p\CloudContent" DisableCloudOptimizedContent 1
  Set-Reg "$p\Windows Search" AllowCortana 0
  Set-Reg "$p\Windows Search" DisableWebSearch 1
  Set-Reg "$p\Windows Search" ConnectedSearchUseWeb 0
  Set-Reg "$p\Windows Feeds" EnableFeeds 0
  Set-Reg "$p\GameDVR" AllowGameDVR 0
  Set-Reg "$p\OOBE" DisablePrivacyExperience 1
  Set-Reg "$p\System" EnableActivityFeed 0
  Set-Reg "$p\WindowsUpdate\AU" NoAutoRebootWithLoggedOnUsers 1   # no restarts in the middle of a lesson
  Set-Reg 'HKLM\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\System' EnableFirstLogonAnimation 0
  # Edge: no first-run wizard, no background processes after the window is closed.
  $edge = 'HKLM\SOFTWARE\Policies\Microsoft\Edge'
  Set-Reg $edge HideFirstRunExperience 1
  Set-Reg $edge StartupBoostEnabled 0
  Set-Reg $edge BackgroundModeEnabled 0
  Set-Reg $edge ShowRecommendationsEnabled 0
}

Invoke-Section 'Copilot, and apps Windows Update installs by itself (new Outlook, Dev Home)' {
  Set-Reg 'HKLM\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot' TurnOffWindowsCopilot 1
  foreach ($k in 'OutlookUpdate', 'DevHomeUpdate') {
    cmd.exe /c "reg.exe delete `"HKLM\SOFTWARE\Microsoft\WindowsUpdate\Orchestrator\UScheduler_Oobe\$k`" /f >nul 2>&1"
  }
}

Invoke-Section 'Windows components: Internet Explorer, Fax and Scan, Steps Recorder, Math Input Panel, Quick Assist' {
  foreach ($cap in 'Browser.InternetExplorer~~~~0.0.11.0', 'Print.Fax.Scan~~~~0.0.1.0', 'App.StepsRecorder~~~~0.0.1.0',
    'MathRecognizer~~~~0.0.1.0', 'App.Support.QuickAssist~~~~0.0.1.0') {
    $c = Get-WindowsCapability -Online -Name $cap -ErrorAction SilentlyContinue
    if ($c -and $c.State -eq 'Installed') {
      try { Remove-WindowsCapability -Online -Name $cap | Out-Null; Write-Host "  removed $($cap.Split('~')[0])" }
      catch { Write-Host "  could not remove $($cap.Split('~')[0])" }
    }
  }
}

Invoke-Section 'OneDrive' {
  Set-Reg 'HKLM\SOFTWARE\Policies\Microsoft\Windows\OneDrive' DisableFileSyncNGSC 1
  Get-Process OneDrive -ErrorAction SilentlyContinue | Stop-Process -Force
  foreach ($exe in "$env:SystemRoot\SysWOW64\OneDriveSetup.exe", "$env:SystemRoot\System32\OneDriveSetup.exe") {
    if (Test-Path $exe) { Start-Process $exe -ArgumentList '/uninstall' -Wait; break }
  }
}

# Settings that live in each user's registry: applied to the Default profile (every new
# user, the student included) and to the student's profile if it already exists.
function Set-UserTweaks([string]$root) {
  $cdm = "$root\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager"
  foreach ($v in 'ContentDeliveryAllowed', 'OemPreInstalledAppsEnabled', 'PreInstalledAppsEnabled',
    'PreInstalledAppsEverEnabled', 'SilentInstalledAppsEnabled', 'SystemPaneSuggestionsEnabled',
    'SoftLandingEnabled', 'SubscribedContentEnabled', 'FeatureManagementEnabled', 'RotatingLockScreenEnabled',
    'RotatingLockScreenOverlayEnabled', 'SubscribedContent-310093Enabled', 'SubscribedContent-338388Enabled',
    'SubscribedContent-338389Enabled', 'SubscribedContent-338393Enabled', 'SubscribedContent-353694Enabled',
    'SubscribedContent-353696Enabled', 'SubscribedContent-353698Enabled') {
    Set-Reg $cdm $v 0
  }
  $search = "$root\Software\Microsoft\Windows\CurrentVersion\Search"
  Set-Reg $search BingSearchEnabled 0
  Set-Reg $search CortanaConsent 0
  Set-Reg $search SearchboxTaskbarMode 1                       # search icon instead of the wide box
  $adv = "$root\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"
  Set-Reg $adv ShowCortanaButton 0
  Set-Reg $adv ShowTaskViewButton 0
  Set-Reg $adv ShowCopilotButton 0
  Set-Reg "$adv\People" PeopleBand 0
  Set-Reg "$root\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo" Enabled 0
  Set-Reg "$root\Software\Microsoft\Windows\CurrentVersion\Privacy" TailoredExperiencesWithDiagnosticDataEnabled 0
  Set-Reg "$root\System\GameConfigStore" GameDVR_Enabled 0
  Set-Reg "$root\Software\Microsoft\GameBar" AutoGameModeEnabled 0
  # Visual effects: "Adjust for best performance", but keep smooth fonts.
  Set-Reg "$root\Software\Microsoft\Windows\CurrentVersion\Explorer\VisualEffects" VisualFXSetting 2
  Set-Reg "$root\Control Panel\Desktop" UserPreferencesMask '9012038010000000' 'REG_BINARY'
  Set-Reg "$root\Control Panel\Desktop" FontSmoothing '2' 'REG_SZ'
  Set-Reg "$root\Control Panel\Desktop\WindowMetrics" MinAnimate '0' 'REG_SZ'
  Set-Reg "$root\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize" EnableTransparency 0
  cmd.exe /c "reg.exe delete `"$root\Software\Microsoft\Windows\CurrentVersion\Run`" /v OneDriveSetup /f >nul 2>&1"
}

function Invoke-OnHive([string]$datFile, [string]$mount) {
  & reg.exe load "HKU\$mount" $datFile | Out-Null
  if ($LASTEXITCODE -ne 0) { Write-Host "  could not load $datFile"; return }
  try { Set-UserTweaks "HKU\$mount" } finally {
    [gc]::Collect(); Start-Sleep -Milliseconds 500
    & reg.exe unload "HKU\$mount" | Out-Null
  }
}

Invoke-Section 'Taskbar, Start and visual effects for new users and the student' {
  Invoke-OnHive 'C:\Users\Default\NTUSER.DAT' 'LabDefault'
  # Empty Start tiles for new profiles: no ad tiles, the app list stays.
  $shell = 'C:\Users\Default\AppData\Local\Microsoft\Windows\Shell'
  New-Item -ItemType Directory -Force $shell | Out-Null
  [IO.File]::WriteAllText("$shell\LayoutModification.xml", @'
<LayoutModificationTemplate Version="1" xmlns="http://schemas.microsoft.com/Start/2014/LayoutModification"
  xmlns:defaultlayout="http://schemas.microsoft.com/Start/2014/FullDefaultLayout"
  xmlns:start="http://schemas.microsoft.com/Start/2014/StartLayout">
  <LayoutOptions StartTileGroupCellWidth="6" />
  <DefaultLayoutOverride>
    <StartLayoutCollection>
      <defaultlayout:StartLayout GroupCellWidth="6" />
    </StartLayoutCollection>
  </DefaultLayoutOverride>
</LayoutModificationTemplate>
'@, [Text.Encoding]::UTF8)
  $user = Get-LocalUser -Name $Student -ErrorAction SilentlyContinue
  if ($user) {
    $sid = $user.SID.Value
    $prof = Get-CimInstance Win32_UserProfile -Filter "SID='$sid'"
    if (Test-Path "Registry::HKEY_USERS\$sid") { Set-UserTweaks "HKU\$sid" }
    elseif ($prof -and (Test-Path "$($prof.LocalPath)\NTUSER.DAT")) { Invoke-OnHive "$($prof.LocalPath)\NTUSER.DAT" 'LabStudent' }
  }
}

Invoke-Section 'Background services' {
  # Telemetry, Xbox, maps, demo mode, fax, media sharing, search indexing.
  foreach ($svc in 'DiagTrack', 'dmwappushservice', 'XblAuthManager', 'XblGameSave', 'XboxNetApiSvc',
    'XboxGipSvc', 'MapsBroker', 'RetailDemo', 'Fax', 'WMPNetworkSvc', 'WSearch', 'lfsvc', 'wisvc') {
    $s = Get-Service $svc -ErrorAction SilentlyContinue
    if (-not $s) { continue }
    try {
      Stop-Service $svc -Force -ErrorAction SilentlyContinue
      Set-Service $svc -StartupType Disabled
      Write-Host "  disabled $svc"
    } catch { Write-Host "  could not disable $svc" }
  }
}

Invoke-Section 'Power: never sleeps (the panel must reach the PC), no hibernation file' {
  & powercfg.exe /setactive SCHEME_MIN                 # High performance
  foreach ($s in 'ac', 'dc') {                         # on mains and on battery
    & powercfg.exe /change "standby-timeout-$s" 0
    & powercfg.exe /change "hibernate-timeout-$s" 0
  }
  & powercfg.exe /change monitor-timeout-ac 15
  & powercfg.exe /change monitor-timeout-dc 10
  # Laptop lid: do nothing, also on battery. Power button: shut down (not sleep).
  foreach ($set in 'setacvalueindex', 'setdcvalueindex') {
    & powercfg.exe "/$set" SCHEME_MIN SUB_BUTTONS LIDACTION 0
    & powercfg.exe "/$set" SCHEME_MIN SUB_BUTTONS PBUTTONACTION 3
    & powercfg.exe "/$set" SCHEME_MIN SUB_BUTTONS SBUTTONACTION 0
  }
  & powercfg.exe /setactive SCHEME_MIN
  # The same as computer policy, so no power plan or user can bring sleep back.
  # "Allow standby states" off removes Sleep everywhere, Start menu included.
  $pol = 'HKLM\SOFTWARE\Policies\Microsoft\Power\PowerSettings'
  $settings = @{
    'abfc2519-3608-4c2a-94ea-171b0ed546ab' = 0   # allow standby states (S1-S3)
    '29f6c1db-86da-48c5-9fdb-f2b67b1f44da' = 0   # sleep after
    '7bc4a2f9-d8fc-4469-b07b-33eb785aaca0' = 0   # unattended sleep after
    '9d7815a6-7ee4-497e-8888-515a05f02364' = 0   # hibernate after
    '5ca83367-6e45-459f-a27b-476b1d01c936' = 0   # lid close: do nothing
    '7648efa3-dd9c-4e3e-b566-50f929386280' = 3   # power button: shut down
    '96996bc0-ad50-47ec-923b-6f41874dd9eb' = 0   # sleep button: do nothing
  }
  foreach ($g in $settings.Keys) {
    Set-Reg "$pol\$g" ACSettingIndex $settings[$g]
    Set-Reg "$pol\$g" DCSettingIndex $settings[$g]
  }
  & powercfg.exe /hibernate off                        # frees disk space equal to the RAM size
  # Wi-Fi and Ethernet adapters stay on, so the panel does not lose the PC.
  foreach ($nic in @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue)) {
    try { Set-NetAdapterPowerManagement -Name $nic.Name -AllowComputerToTurnOffDevice Disabled -ErrorAction Stop } catch { }
  }
}

Invoke-Section 'Temporary files' {
  foreach ($d in @("$env:SystemRoot\Temp", $env:TEMP) | Where-Object { $_ -and (Test-Path $_) }) {
    Get-ChildItem $d -Force -ErrorAction SilentlyContinue | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue
  }
  # Removes old copies of Windows components. Takes 10-30 minutes, so it runs in the
  # background as SYSTEM; the PC can be used meanwhile.
  $system = (New-Object Security.Principal.SecurityIdentifier 'S-1-5-18').Translate([Security.Principal.NTAccount]).Value
  Register-ScheduledTask -TaskName 'labctl-cleanup' -Force `
    -Action (New-ScheduledTaskAction -Execute "$env:SystemRoot\System32\Dism.exe" -Argument '/Online /Cleanup-Image /StartComponentCleanup') `
    -Principal (New-ScheduledTaskPrincipal -UserId $system -LogonType ServiceAccount -RunLevel Highest) `
    -Settings (New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Hours 2)) | Out-Null
  Start-ScheduledTask -TaskName 'labctl-cleanup'
  Write-Host '  component cleanup started in the background'
}
