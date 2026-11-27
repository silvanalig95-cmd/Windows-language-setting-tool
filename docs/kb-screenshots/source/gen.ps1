param([string]$Path, [string]$Out)
$ErrorActionPreference = 'Stop'
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $Path), [ref]$null, [ref]$null)
$assign = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text -eq '$LPEngineScript' }, $true)
$t = $assign.Right.Expression.ScriptBlock.Extent.Text
New-Module -Name LanguageProfileEngine -ScriptBlock ([scriptblock]::Create($t.Substring(1, $t.Length - 2))) | Import-Module -Force -DisableNameChecking

function New-State([string[]]$Langs, [hashtable]$Tips, [string]$Ui, [string]$Fmt, [int]$Geo, [string[]]$PreloadTips, $Sync, [string[]]$Hidden = @(), $OptOut = $null, [string[]]$BackupLangs = @(), [string[]]$BackupTips = @(), [int[]]$Ctf = @()) {
    $lt = [ordered]@{}; foreach ($l in $Langs) { $lt[$l] = @($Tips[$l]) }
    $all = @(); foreach ($l in $Langs) { $all += @($Tips[$l]) }
    $ids = @{}; foreach ($l in $Langs) { $c = [Globalization.CultureInfo]::GetCultureInfo($l); $ids[$l] = $c.LCID }
    [pscustomobject]@{ Languages = $Langs; LanguageTips = $lt; Tips = $all; LangIds = $ids; InputMethodOverride = $all[0]; UILanguage = $Ui; UILanguageOverride = $null; UILanguageCurrent = $Ui; UILanguagePending = $null; MachineUILanguage = $Ui
        Format = $Fmt; CultureOptOut = $OptOut; GeoId = $Geo; Preload = @(); PreloadTips = $PreloadTips; Substitutes = @{}; Hidden = $Hidden
        BackupExists = ($BackupLangs.Count -gt 0); BackupLanguages = $BackupLangs; BackupTips = $BackupTips; CtfLangIds = $Ctf; CtfForeignLangIds = @($Ctf | Where-Object { $_ -ne 0x409 }); SyncEnabled = $Sync }
}
$user = New-State -Langs @('en-US', 'en-GB') -Tips @{ 'en-US' = @('0409:00000807', '0409:00000409'); 'en-GB' = @('0809:00000809') } -Ui 'en-US' -Fmt 'en-US' -Geo 223 -PreloadTips @('0409:00000807', '0409:00000409', '0809:00000809') -Sync $null -BackupLangs @('en-US') -BackupTips @('0409:00000409') -Ctf @(0x409, 0x809)
$lock = New-State -Langs @('en-US') -Tips @{ 'en-US' = @('0409:00000409', '0409:00000807') } -Ui 'en-US' -Fmt 'en-US' -Geo 244 -PreloadTips @('0409:00000409', '0409:00000807') -Sync $null -BackupLangs @('en-US') -BackupTips @('0409:00000409', '0409:00000807') -Ctf @(0x409)
$def = New-State -Langs @('en-US') -Tips @{ 'en-US' = @('0409:00000409') } -Ui $null -Fmt 'en-US' -Geo 244 -PreloadTips @('0409:00000409') -Sync $null -Ctf @(0x409)
$other = New-State -Langs @('de-CH') -Tips @{ 'de-CH' = @('0807:00000807') } -Ui 'en-US' -Fmt 'de-CH' -Geo 223 -PreloadTips @('0807:00000807') -Sync $null
$profiles = @(
    [pscustomobject]@{ Id = 'user:S-1-5-21-1-2-3-1104'; Kind = 'User'; Sid = 'S-1-5-21-1-2-3-1104'; Name = 'CONTOSO\j.doe'; ProfilePath = 'C:\Users\j.doe'; HivePath = 'C:\Users\j.doe\NTUSER.DAT'; HiveExists = $true; SignedIn = $true; SessionIds = @(1); HiveLoaded = $true; IsProcessUser = $false; Method = 'Task'; State = $user; StateError = $null; Policies = @() }
    [pscustomobject]@{ Id = 'user:S-1-5-21-1-2-3-1187'; Kind = 'User'; Sid = 'S-1-5-21-1-2-3-1187'; Name = 'CONTOSO\m.muster'; ProfilePath = 'C:\Users\m.muster'; HivePath = 'C:\Users\m.muster\NTUSER.DAT'; HiveExists = $true; SignedIn = $false; SessionIds = @(); HiveLoaded = $false; IsProcessUser = $false; Method = 'Offline'; State = $other; StateError = $null; Policies = @() }
    [pscustomobject]@{ Id = 'user:S-1-5-21-1-2-3-2001'; Kind = 'User'; Sid = 'S-1-5-21-1-2-3-2001'; Name = 'CONTOSO\adm-jdoe'; ProfilePath = 'C:\Users\adm-jdoe'; HivePath = 'C:\Users\adm-jdoe\NTUSER.DAT'; HiveExists = $true; SignedIn = $false; SessionIds = @(); HiveLoaded = $true; IsProcessUser = $true; Method = 'Loaded'; State = $lock; StateError = $null; Policies = @() }
)
$layouts = @(
    @{ Id = '00000807'; Name = 'Swiss German' }, @{ Id = '0000100C'; Name = 'Swiss French' }, @{ Id = '00000409'; Name = 'US' }, @{ Id = '00000809'; Name = 'United Kingdom' },
    @{ Id = '00000407'; Name = 'German' }, @{ Id = '0000040C'; Name = 'French' }, @{ Id = '00000410'; Name = 'Italian' }, @{ Id = '00020409'; Name = 'United States-International' }
) | ForEach-Object { [pscustomobject]@{ Id = $_.Id; Name = $_.Name; File = 'x.dll'; FileExists = $true; Display = ('{0}  ({1})' -f $_.Name, $_.Id) } }
$snap = [pscustomobject]@{
    ScanTime = Get-Date
    Os = [pscustomobject]@{ Name = 'Windows 11 Enterprise 25H2 (build 26200.7171)'; Build = 26200; IsWin11 = $true; SingleLanguage = $false; EditionId = 'Enterprise'; MUILanguages = @('en-US', 'de-DE') }
    Process = [pscustomobject]@{ UserName = 'CONTOSO\adm-jdoe'; Sid = 'S-1-5-21-1-2-3-2001'; IsSystem = $false; IsAdmin = $true; LanguageMode = 'FullLanguage' }
    Capabilities = [pscustomobject]@{ InstallLanguage = $true; InstallLanguageExcludeFeatures = $true; GetInstalledLanguage = $true; UninstallLanguage = $true; SetSystemPreferredUILanguage = $true; GetSystemPreferredUILanguage = $true; CopyUserInternationalSettingsToSystem = $true; AddWindowsPackage = $true; TaskScheduler = $true }
    Languages = [pscustomobject]@{ Installed = @('en-US', 'de-DE'); FullPack = @('en-US', 'de-DE'); LxpOnly = @(); Details = @(); SystemPreferredUILanguage = 'en-US'; SystemLocale = 'de-CH'; InstallLanguage = 'en-US' }
    Machine = [pscustomobject]@{ IgnoreRemoteKeyboardLayout = $null; Policies = @(); Wsus = [pscustomobject]@{ UseWUServer = $null; WUServer = $null; RepairContentServerSource = $null; LocalSourcePath = $null; UseWindowsUpdate = $null }; PendingReboot = [pscustomobject]@{ Pending = $false; Reasons = @() }; ExecutionPolicy = 'Undefined' }
    Profiles = $profiles
    LockScreen = [pscustomobject]@{ Id = 'lockscreen'; Kind = 'LockScreen'; Name = 'Lock/welcome screen (SYSTEM)'; State = $lock; StateError = $null; Policies = @() }
    NewUsers = [pscustomobject]@{ Id = 'newusers'; Kind = 'NewUsers'; Name = 'New users (Default profile)'; HivePath = 'C:\Users\Default\NTUSER.DAT'; State = $def; StateError = $null; Policies = @() }
    KeyboardLayouts = $layouts
    Errors = @()
}
$sel = New-LPSelection -PresetName 'Standard' -DisplayLanguage 'en-US' -RegionalFormat 'de-CH' -GeoId 223 -Keyboards @('00000807') -TargetIds @(Get-LPDefaultTargetIds $snap) -UninstallOthers $true
$r = Test-LPReadiness -Snapshot $snap -Selection $sel
$plan = New-LPPlan -Snapshot $snap -Selection $sel -Readiness $r
$conv = { param($ls) @($ls | Where-Object { $_ } | ForEach-Object { [ordered]@{ Level = $_.Level; Text = $_.Text; Detail = @($_.Detail | Where-Object { $_ }); Steps = @($_.Steps | Where-Object { $_ }) } }) }
$res = [ordered]@{
    DefaultTargets = @(Get-LPDefaultTargetIds $snap)
    Summary = Get-LPReadinessSummary $r
    Readiness = & $conv (@(Get-LPReadinessLines $r | Where-Object { $_.Level -ne 'Heading1' }))
    ReadinessFull = & $conv (@(Get-LPReadinessLines $r))
    Plan = & $conv $plan.Lines
    Confirm = Get-LPPlanSummaryText -Plan $plan -Snapshot $snap
    Status = & $conv (Get-LPStatusLines -Snapshot $snap -Selection $sel)
    Uninstall = 'Will be UNINSTALLED on this PC: ' + (Format-LPLanguageNames @(Get-LPOtherLanguagePacks -Snapshot $snap -DisplayLanguage 'en-US' -KeepSystemUILanguage $false))
    KbNote = ('Attached to {0} as {1}. The taskbar shows the display language (e.g. ENG) while typing with these keyboards - expected.' -f $sel.DisplayLanguage, (@($sel.Tips) -join ', '))
    CanApply = $r.CanApply
}
$rl = @(
    (New-LPLine 'Heading1' 'Result'), (New-LPLine 'OK' 'Done - a restart is needed.'),
    (New-LPLine 'OK' 'Set system preferred UI language to en-US: Done'), (New-LPLine 'OK' 'Block Remote Desktop keyboard injection: Done'),
    (New-LPLine 'OK' 'Apply the profile to the SYSTEM account (lock screen) as reference: Done'), (New-LPLine 'OK' 'Copy to LocalService and NetworkService: Done'),
    (New-LPLine 'OK' 'Write the Default profile (new users): Done'), (New-LPLine 'OK' 'Apply to CONTOSO\j.doe: Done' @("applied in the user's session")),
    (New-LPLine 'OK' 'Uninstall other language packs: Done'),
    (New-LPLine 'Info' 'Sign out and in again (display language): CONTOSO\j.doe'),
    (New-LPLine 'Info' 'Restart needed: the lock/welcome screen changed (Windows loads its language and keyboard at startup), language packs were removed (Windows finishes removing them during the restart)'),
    (New-LPLine 'Info' 'Backup: C:\ProgramData\LanguageProfile\Backups\20261127-094212_apply'),
    (New-LPLine 'Info' 'Log: C:\ProgramData\LanguageProfile\Logs\LanguageProfile_20261127-094212_Apply_5120.log'))
$res['Result'] = & $conv $rl
$res['ResultText'] = (Format-LPReportText $rl).Trim()
[IO.File]::WriteAllText($Out, ($res | ConvertTo-Json -Depth 8))
