<#
.SYNOPSIS
    Unit tests for the pure parts of the Language Profile engine (no registry, no changes).
    Runs in PowerShell 7 on any OS (CI/Linux) and in Windows PowerShell 5.1:
        pwsh -File tests/Engine.Tests.ps1
    The engine script block is extracted from LanguageProfile.ps1 via the AST, so the script's
    PowerShell 5.1 guard and the UI are not executed.
#>
param([string]$Path = (Join-Path $PSScriptRoot '..\LanguageProfile.ps1'))
$ErrorActionPreference = 'Stop'

# Minimal in-memory registry with the RegistryKey methods the engine uses (case-insensitive like the real one).
class FakeNode {
    [hashtable]$Values = @{}
    [hashtable]$Kinds = @{}
    [hashtable]$Subs = @{}
}
class FakeKey {
    [FakeNode]$Node
    FakeKey([FakeNode]$n) { $this.Node = $n }
    hidden [FakeNode] Walk([string]$path, [bool]$create) {
        $n = $this.Node
        foreach ($part in $path.Split('\')) {
            if ($part -eq '') { continue }
            if (-not $n.Subs.ContainsKey($part)) {
                if (-not $create) { return $null }
                $n.Subs[$part] = [FakeNode]::new()
            }
            $n = $n.Subs[$part]
        }
        return $n
    }
    [object] OpenSubKey([string]$p) { return $this.OpenSubKey($p, $false) }
    [object] OpenSubKey([string]$p, [bool]$w) { $n = $this.Walk($p, $false); if ($null -eq $n) { return $null }; return [FakeKey]::new($n) }
    [object] CreateSubKey([string]$p) { return [FakeKey]::new($this.Walk($p, $true)) }
    [string[]] GetValueNames() { return [string[]]@($this.Node.Values.Keys) }
    [string[]] GetSubKeyNames() { return [string[]]@($this.Node.Subs.Keys) }
    [object] GetValue([string]$n) { return $this.GetValue($n, $null) }
    [object] GetValue([string]$n, [object]$d) { if ($this.Node.Values.ContainsKey($n)) { return $this.Node.Values[$n] }; return $d }
    [object] GetValue([string]$n, [object]$d, [object]$o) { return $this.GetValue($n, $d) }
    [object] GetValueKind([string]$n) { return [Microsoft.Win32.RegistryValueKind]$this.Node.Kinds[$n] }
    [void] SetValue([string]$n, [object]$v, [object]$k) { $this.Node.Values[$n] = $v; $this.Node.Kinds[$n] = [string]$k }
    [void] DeleteValue([string]$n, [bool]$t) { $this.Node.Values.Remove($n); $this.Node.Kinds.Remove($n) }
    [void] DeleteSubKeyTree([string]$p, [bool]$t) {
        $parts = @($p.Split('\') | Where-Object { $_ })
        $n = $this.Node
        for ($i = 0; $i -lt $parts.Count - 1; $i++) { if (-not $n.Subs.ContainsKey($parts[$i])) { return }; $n = $n.Subs[$parts[$i]] }
        $n.Subs.Remove($parts[$parts.Count - 1])
    }
    [void] Close() { }
}

$tokens = $null; $errors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Resolve-Path $Path), [ref]$tokens, [ref]$errors)
if ($errors.Count) { throw "Parse errors in $Path" }
$assign = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.AssignmentStatementAst] -and $n.Left.Extent.Text -eq '$LPEngineScript' }, $true)
$engineText = $assign.Right.Expression.ScriptBlock.Extent.Text
$engineText = $engineText.Substring(1, $engineText.Length - 2)
New-Module -Name LanguageProfileEngine -ScriptBlock ([scriptblock]::Create($engineText)) | Import-Module -Force -DisableNameChecking

$script:pass = 0; $script:fail = 0
function Assert([bool]$Condition, [string]$Name) {
    if ($Condition) { $script:pass++; Write-Host "  ok   $Name" -ForegroundColor Green }
    else { $script:fail++; Write-Host "  FAIL $Name" -ForegroundColor Red }
}
function Eq($a, $b) { return ((@($a) -join '|') -eq (@($b) -join '|')) }

# ------------------------------------------------------------------------------------------------
Write-Host 'Tips and selection'
Assert ((ConvertTo-LPTip -Lcid 0x409 -LayoutId '00000807') -eq '0409:00000807') 'tip format LLLL:KKKKKKKK'
$sel = New-LPSelection -DisplayLanguage 'en-us' -RegionalFormat 'de-ch' -Keyboards @('00000807', 'bad', '00000807') -TargetIds @('lockscreen', 'newusers')
Assert ($sel.DisplayLanguage -eq 'en-US') 'display language canonicalized'
Assert ($sel.RegionalFormat -eq 'de-CH') 'format canonicalized'
Assert (Eq $sel.Keyboards @('00000807')) 'keyboards deduplicated'
Assert (Eq $sel.InvalidKeyboards @('bad')) 'invalid keyboard reported'
Assert (Eq $sel.Tips @('0409:00000807')) 'tips built from display LCID'
Assert ($sel.GeoId -eq 223) 'GeoId defaults to the format''s region (223 = Switzerland)'
Assert ($sel.SystemLocale -eq 'de-CH') 'system locale defaults to the format'

# ------------------------------------------------------------------------------------------------
Write-Host 'Preload rewrite'
$p = Get-LPPreloadPlan -DesiredTips @('0409:00000807') -Preload @('00000409') -Substitutes @{}
Assert (Eq $p.Preload @('d0010409')) 'US keyboard replaced by substitute entry for Swiss German on en-US'
Assert ($p.Substitutes['d0010409'] -eq '00000807') 'substitute d0010409 -> 00000807'
Assert (Eq ($p.Removed | ForEach-Object Tip) @('0409:00000409')) 'US keyboard reported as removed'

$p = Get-LPPreloadPlan -DesiredTips @('0409:00000807') -Preload @('d0010409', '00000807', '00000409', 'garbage') -Substitutes @{ 'd0010409' = '00000807'; 'd0020407' = '00000409' }
Assert (Eq $p.Preload @('d0010409')) 'existing substitute kept, others removed'
Assert (@($p.Substitutes.Keys).Count -eq 1) 'unreferenced substitutes dropped'
Assert (@($p.Removed).Count -eq 3) 'hidden 0807:00000807, 0409:00000409 and garbage removed'

$p = Get-LPPreloadPlan -DesiredTips @('0409:00000807', '0409:00000409') -Preload @('00000409', 'd0010409') -Substitutes @{ 'D0010409' = '00000807' }
Assert (Eq $p.Preload @('d0010409', '00000409')) 'reordered to desired order (first = default), case-insensitive substitutes'

$p = Get-LPPreloadPlan -DesiredTips @('0409:00000807') -Preload @('d0010409', 'd0020409') -Substitutes @{ 'd0010409' = '00000409'; 'd0020409' = '00000807' }
Assert (Eq $p.Preload @('d0020409')) 'picks the substitute that maps to the desired layout'

$p = Get-LPPreloadPlan -DesiredTips @('0409:00000807', '0409:0000100C') -Preload @() -Substitutes @{ 'd0010409' = '00000409' }
Assert (Eq $p.Preload @('d0020409', 'd0030409')) 'new substitute names avoid existing ones'
Assert (Eq $p.Added @('0409:00000807', '0409:0000100C')) 'added tips reported'

$p = Get-LPPreloadPlan -DesiredTips @('0807:00000807') -Preload @('00000807', '00000807') -Substitutes @{}
Assert (Eq $p.Preload @('00000807')) 'duplicate entries collapse'

# ------------------------------------------------------------------------------------------------
Write-Host 'Readiness and plan'
function New-FakeState([string[]]$Langs, [hashtable]$Tips, [string]$Ui, [string]$Fmt, [int]$Geo, [string[]]$PreloadTips, $Sync = $null, [string[]]$Hidden = @()) {
    $lt = [ordered]@{}
    foreach ($l in $Langs) { $lt[$l] = @($Tips[$l]) }
    $all = @(); foreach ($l in $Langs) { $all += @($Tips[$l]) }
    [pscustomobject]@{ Languages = $Langs; LanguageTips = $lt; Tips = $all; InputMethodOverride = $all[0]; UILanguage = $Ui; UILanguagePending = $null; MachineUILanguage = $Ui
        Format = $Fmt; GeoId = $Geo; Preload = @(); PreloadTips = $PreloadTips; Substitutes = @{}; Hidden = $Hidden; SyncEnabled = $Sync }
}
function New-FakeSnapshot([string[]]$Installed = @('en-US'), [string[]]$Full = @('en-US'), [bool]$InstallLanguage = $true, [bool]$Win11 = $true, [bool]$PendingReboot = $false, $Policies = @(), $Wsus = $null, [string]$SysUi = 'en-US') {
    $gerState = New-FakeState -Langs @('de-CH', 'en-US') -Tips @{ 'de-CH' = @('0807:00000807'); 'en-US' = @('0409:00000409') } -Ui 'de-DE' -Fmt 'de-CH' -Geo 223 -PreloadTips @('0807:00000807', '0409:00000409') -Hidden @('0407:00000407')
    $profiles = @(
        [pscustomobject]@{ Id = 'user:S-1-5-21-1-2-3-1001'; Kind = 'User'; Sid = 'S-1-5-21-1-2-3-1001'; Name = 'PC\alice'; ProfilePath = 'C:\Users\alice'; HivePath = 'C:\Users\alice\NTUSER.DAT'; HiveExists = $true; SignedIn = $true; SessionIds = @(1); HiveLoaded = $true; IsProcessUser = $false; Method = 'Task'; State = $gerState; StateError = $null; Policies = @() }
        [pscustomobject]@{ Id = 'user:S-1-5-21-1-2-3-1002'; Kind = 'User'; Sid = 'S-1-5-21-1-2-3-1002'; Name = 'PC\bob'; ProfilePath = 'C:\Users\bob'; HivePath = 'C:\Users\bob\NTUSER.DAT'; HiveExists = $true; SignedIn = $false; SessionIds = @(); HiveLoaded = $false; IsProcessUser = $false; Method = 'Offline'; State = $gerState; StateError = $null; Policies = @() }
        [pscustomobject]@{ Id = 'user:S-1-5-21-1-2-3-500'; Kind = 'User'; Sid = 'S-1-5-21-1-2-3-500'; Name = 'PC\admin'; ProfilePath = 'C:\Users\admin'; HivePath = 'C:\Users\admin\NTUSER.DAT'; HiveExists = $true; SignedIn = $false; SessionIds = @(); HiveLoaded = $true; IsProcessUser = $true; Method = 'Loaded'; State = $gerState; StateError = $null; Policies = @() }
    )
    $w = $Wsus
    if (-not $w) { $w = [pscustomobject]@{ UseWUServer = $null; WUServer = $null; RepairContentServerSource = $null; LocalSourcePath = $null; UseWindowsUpdate = $null } }
    [pscustomobject]@{
        ScanTime     = Get-Date
        Os           = [pscustomobject]@{ Name = 'Windows test'; Build = $(if ($Win11) { 26100 } else { 19045 }); IsWin11 = $Win11; SingleLanguage = $false; EditionId = 'Professional'; MUILanguages = $Full }
        Process      = [pscustomobject]@{ UserName = 'PC\admin'; Sid = 'S-1-5-21-1-2-3-500'; IsSystem = $false; IsAdmin = $true; LanguageMode = 'FullLanguage' }
        Capabilities = [pscustomobject]@{ InstallLanguage = $InstallLanguage; InstallLanguageExcludeFeatures = $true; GetInstalledLanguage = $true; UninstallLanguage = $true; SetSystemPreferredUILanguage = $true; GetSystemPreferredUILanguage = $true; CopyUserInternationalSettingsToSystem = $Win11; AddWindowsPackage = $true; TaskScheduler = $true }
        Languages    = [pscustomobject]@{ Installed = $Installed; FullPack = $Full; LxpOnly = @($Installed | Where-Object { $Full -notcontains $_ }); Details = @(); SystemPreferredUILanguage = $SysUi; SystemLocale = 'de-CH'; InstallLanguage = $SysUi }
        Machine      = [pscustomobject]@{ IgnoreRemoteKeyboardLayout = $null; Policies = $Policies; Wsus = $w; PendingReboot = [pscustomobject]@{ Pending = $PendingReboot; Reasons = @(if ($PendingReboot) { 'test' }) }; ExecutionPolicy = 'Undefined' }
        Profiles     = $profiles
        LockScreen   = [pscustomobject]@{ Id = 'lockscreen'; Kind = 'LockScreen'; Name = 'Lock screen'; State = $gerState; StateError = $null; Policies = @() }
        NewUsers     = [pscustomobject]@{ Id = 'newusers'; Kind = 'NewUsers'; Name = 'New users'; HivePath = 'C:\Users\Default\NTUSER.DAT'; State = $gerState; StateError = $null; Policies = @() }
        KeyboardLayouts = @([pscustomobject]@{ Id = '00000807'; Name = 'Swiss German'; File = 'KBDSG.DLL'; FileExists = $true; Display = 'Swiss German (00000807)' }, [pscustomobject]@{ Id = '00000409'; Name = 'US'; File = 'KBDUS.DLL'; FileExists = $true; Display = 'US (00000409)' })
        Errors       = @()
    }
}
$std = New-LPSelection -DisplayLanguage 'en-US' -RegionalFormat 'de-CH' -GeoId 223 -Keyboards @('00000807') -TargetIds @('user:S-1-5-21-1-2-3-1001', 'lockscreen', 'newusers')

# English Windows: everything present
$snap = New-FakeSnapshot
Assert (Eq (Get-LPDefaultTargetIds $snap) @('user:S-1-5-21-1-2-3-1001', 'lockscreen', 'newusers')) 'default targets = signed-in user + lock screen + new users'
$r = Test-LPReadiness -Snapshot $snap -Selection $std
Assert ($r.CanApply) 'standard preset ready on English Windows'
Assert (-not $r.PackNeeded) 'no pack needed'
Assert (@($r.Items | Where-Object { $_.State -eq 'Blocked' }).Count -eq 0) 'nothing blocked'
$plan = New-LPPlan -Snapshot $snap -Selection $std -Readiness $r
$kinds = @($plan.Steps | ForEach-Object Kind)
Assert (Eq $kinds @('SystemUILanguage', 'RemoteKeyboard', 'Reference', 'SystemAccounts', 'NewUsers', 'User')) "step order: $($kinds -join ',')"
Assert (@($plan.Lines | Where-Object { $_.Level -eq 'Remove' -and $_.Text -like '*de-CH*' }).Count -gt 0) 'preview shows de-CH language being removed'
Assert (@($plan.Lines | Where-Object { $_.Level -eq 'Remove' -and $_.Text -like 'Hidden layout*' }).Count -gt 0) 'preview shows hidden layout being removed'
Assert ((Get-LPPlanSummaryText -Plan $plan -Snapshot $snap) -like '*PC\alice*') 'summary names the target user'

# German Windows, en-US missing, Install-Language available
$snap = New-FakeSnapshot -Installed @('de-DE') -Full @('de-DE') -SysUi 'de-DE'
$r = Test-LPReadiness -Snapshot $snap -Selection $std
Assert ($r.CanApply -and $r.PackNeeded -and $r.PackMethod -eq 'InstallLanguage') 'German Windows: en-US will be installed automatically'
Assert (@($r.Items | Where-Object { $_.Id -eq 'pack' -and $_.State -eq 'Auto' }).Count -eq 1) 'pack item state = Auto'
$plan = New-LPPlan -Snapshot $snap -Selection $std -Readiness $r
Assert ($plan.Steps[0].Kind -eq 'InstallPack') 'install is the first step'
Assert ((@($plan.Lines | ForEach-Object Text) -join ' ') -match 'Install-Language') 'preview mentions Install-Language'

# German Windows, no Install-Language: blocked, cascade, partial possible
$snap = New-FakeSnapshot -Installed @('de-DE') -Full @('de-DE') -InstallLanguage $false -SysUi 'de-DE'
$r = Test-LPReadiness -Snapshot $snap -Selection $std
Assert (-not $r.CanApply) 'blocked when the pack cannot be installed'
Assert (@($r.BlockedParts) -contains 'lockscreen' -and @($r.BlockedParts) -contains 'user:S-1-5-21-1-2-3-1001') 'missing pack blocks account settings (cascade)'
Assert (Eq $r.ReadyParts @('machine')) 'only the machine option is ready'
Assert ($r.CanApplyReadyParts) 'partial apply offered'
$packItem = @($r.Items | Where-Object { $_.Id -eq 'pack' })[0]
Assert ((@($packItem.Steps) -join ' ') -match 'Settings > Time & language' -and (@($packItem.Steps) -join ' ') -match 'DISM /Online /Add-Package') 'manual steps for user and IT'
$plan = New-LPPlan -Snapshot $snap -Selection $std -Readiness $r
Assert (-not $plan.Executable) 'no plan without explicit partial apply'
$plan = New-LPPlan -Snapshot $snap -Selection $std -Readiness $r -ReadyPartsOnly
Assert ((Eq (@($plan.Steps | ForEach-Object Kind)) @('RemoteKeyboard')) -and $plan.ReadyPartsOnly) 'partial plan contains only ready parts'
Assert (@($plan.Lines | Where-Object { $_.Text -like 'PARTIAL*' }).Count -eq 1) 'partial plan says so'

# WSUS hint
$wsus = [pscustomobject]@{ UseWUServer = 1; WUServer = 'http://wsus:8530'; RepairContentServerSource = $null; LocalSourcePath = $null; UseWindowsUpdate = $null }
$snap = New-FakeSnapshot -Installed @('de-DE') -Full @('de-DE') -Wsus $wsus -SysUi 'de-DE'
$r = Test-LPReadiness -Snapshot $snap -Selection $std
Assert (@($r.Items | Where-Object { $_.Id -eq 'wsus' -and $_.State -eq 'Warn' }).Count -eq 1) 'WSUS without repair source -> 0x800f0954 warning'

# Pending reboot + pack needed
$snap = New-FakeSnapshot -Installed @('de-DE') -Full @('de-DE') -PendingReboot $true -SysUi 'de-DE'
$r = Test-LPReadiness -Snapshot $snap -Selection $std
Assert (@($r.Items | Where-Object { $_.Id -eq 'reboot' -and $_.State -eq 'Blocked' }).Count -eq 1) 'pending restart blocks a pack install'
$snap = New-FakeSnapshot -PendingReboot $true
$r = Test-LPReadiness -Snapshot $snap -Selection $std
Assert ($r.CanApply -and @($r.Items | Where-Object { $_.Id -eq 'reboot' -and $_.State -eq 'Warn' }).Count -eq 1) 'pending restart only warns when nothing is installed'
Assert ((@($r.BlockedParts) -contains 'pack') -eq $false) 'nothing blocked without a pack install'
# Pending reboot + pack needed: the cascade blocks the accounts, the machine option stays ready
$snap = New-FakeSnapshot -Installed @('de-DE') -Full @('de-DE') -PendingReboot $true -SysUi 'de-DE'
$r = Test-LPReadiness -Snapshot $snap -Selection $std
Assert ((@($r.BlockedParts) -contains 'pack') -and (@($r.BlockedParts) -contains 'lockscreen') -and (Eq $r.ReadyParts @('machine'))) 'pending restart + pack install: pack and accounts blocked, machine option ready'
# Uninstall on (the default) with nothing to remove: a pending restart must not block (field report)
$un = New-LPSelection -DisplayLanguage 'en-US' -RegionalFormat 'de-CH' -GeoId 223 -Keyboards @('00000807') -TargetIds @('user:S-1-5-21-1-2-3-1001', 'lockscreen', 'newusers') -UninstallOthers $true
$r = Test-LPReadiness -Snapshot (New-FakeSnapshot -PendingReboot $true) -Selection $un
Assert ($r.CanApply -and -not (@($r.AllParts) -contains 'uninstall') -and -not $r.UninstallDeferred) 'uninstall on, no other packs, restart pending: can apply, nothing to uninstall'
$r = Test-LPReadiness -Snapshot (New-FakeSnapshot) -Selection $un
Assert (-not (@($r.AllParts) -contains 'uninstall')) 'uninstall is no part when there is no other pack'
# Other packs + pending restart: everything else applies now, the packs wait for a run after the restart
$snap = New-FakeSnapshot -Installed @('en-US', 'de-DE') -Full @('en-US', 'de-DE') -PendingReboot $true
$r = Test-LPReadiness -Snapshot $snap -Selection $un
$plan = New-LPPlan -Snapshot $snap -Selection $un -Readiness $r
Assert ($r.CanApply -and $r.UninstallDeferred -and (Eq $r.UninstallPacks @('de-DE')) -and -not (@($r.AllParts) -contains 'uninstall')) 'other packs + restart pending: can apply, uninstall deferred'
Assert (@($r.Items | Where-Object { $_.Id -eq 'uninstall' -and $_.State -eq 'Warn' -and $_.Title -like '*after the next restart*de-DE*' }).Count -eq 1) 'readiness says the packs are removed after the restart'
Assert (@($r.Items | Where-Object { $_.Id -eq 'reboot' -and $_.State -eq 'Warn' -and (@($_.Detail) -join ' ') -like '*NOT removed in this run*' }).Count -eq 1) 'restart item says what is held back'
Assert (@($plan.Steps | Where-Object { $_.Kind -eq 'Uninstall' }).Count -eq 0 -and (Eq $plan.DeferredPacks @('de-DE')) -and $plan.Executable) 'plan skips the uninstall and lists the deferred packs'
Assert (@($plan.Lines | Where-Object { $_.Text -like 'Not removed in this run*de-DE*' }).Count -eq 1) 'preview shows the deferred packs'
Assert ((Get-LPPlanSummaryText -Plan $plan -Snapshot $snap) -match 'NOT removed in this run') 'confirmation mentions the deferred packs'
$r = Test-LPReadiness -Snapshot (New-FakeSnapshot -Installed @('en-US', 'de-DE') -Full @('en-US', 'de-DE')) -Selection $un
Assert ((@($r.AllParts) -contains 'uninstall') -and -not $r.UninstallDeferred) 'no restart pending: packs are uninstalled in this run'

# Unknown keyboard
$bad = New-LPSelection -DisplayLanguage 'en-US' -RegionalFormat 'de-CH' -Keyboards @('A0000807') -TargetIds @('lockscreen')
$r = Test-LPReadiness -Snapshot (New-FakeSnapshot) -Selection $bad
Assert (@($r.Items | Where-Object { $_.Id -eq 'kb:A0000807' -and $_.State -eq 'Blocked' }).Count -eq 1) 'custom layout that is not installed is blocked'

# Neutral format
$bad = New-LPSelection -DisplayLanguage 'en-US' -RegionalFormat 'de' -GeoId 223 -Keyboards @('00000807') -TargetIds @('lockscreen')
$r = Test-LPReadiness -Snapshot (New-FakeSnapshot) -Selection $bad
Assert (@($r.Items | Where-Object { $_.Id -eq 'format' -and $_.State -eq 'Blocked' }).Count -eq 1) 'neutral culture is blocked'

# Policy forcing another display language
$pol = @([pscustomobject]@{ Scope = 'Machine'; Label = 'This PC'; Key = 'HKLM\SOFTWARE\Policies\Microsoft\MUI\Settings'; Name = 'PreferredUILanguages'; Value = 'de-DE'; Source = 'Group Policy / Intune' })
$r = Test-LPReadiness -Snapshot (New-FakeSnapshot -Policies $pol) -Selection $std
$pi = @($r.Items | Where-Object { $_.Id -like 'policy:*' })[0]
Assert ($pi.State -eq 'Blocked' -and (@($pi.Detail) -join ' ') -match 'gpresult') 'UI language policy blocks and explains who changes what'
Assert (Eq (@($r.ReadyParts)) @('machine')) 'policy blocks all account settings, machine option stays ready'
$pol = @([pscustomobject]@{ Scope = 'Machine'; Label = 'This PC'; Key = 'HKLM\...'; Name = 'PreferredUILanguages'; Value = 'en-US'; Source = 'GPO' })
$r = Test-LPReadiness -Snapshot (New-FakeSnapshot -Policies $pol) -Selection $std
Assert ($r.CanApply) 'policy that forces the same language is only info'

# LXP-only display language and the lock screen
$snap = New-FakeSnapshot -Installed @('de-DE', 'en-US') -Full @('de-DE') -Win11 $false -InstallLanguage $false -SysUi 'de-DE'
$r = Test-LPReadiness -Snapshot $snap -Selection $std
Assert (Eq (@($r.BlockedParts)) @('lockscreen')) 'Windows 10 + LXP-only, no Install-Language: only the lock screen is blocked'
$snap = New-FakeSnapshot -Installed @('de-DE', 'en-US') -Full @('de-DE') -Win11 $false -SysUi 'de-DE'
$r = Test-LPReadiness -Snapshot $snap -Selection $std
Assert ($r.CanApply -and $r.PackNeeded -and $r.PackMethod -eq 'InstallLanguage') 'Windows 10 + LXP-only + Install-Language: full pack added automatically'
$snap = New-FakeSnapshot -Installed @('de-DE', 'en-US') -Full @('de-DE') -Win11 $false -SysUi 'de-DE' -PendingReboot $true
$r = Test-LPReadiness -Snapshot $snap -Selection $std
Assert ((Eq (@($r.ReadyParts | Sort-Object)) @('machine', 'newusers', 'user:S-1-5-21-1-2-3-1001')) -and -not (@($r.ReadyParts) -contains 'lockscreen')) 'blocked full-pack upgrade only blocks the lock screen'
$snap = New-FakeSnapshot -Installed @('de-DE', 'en-US') -Full @('de-DE') -Win11 $true -SysUi 'de-DE'
$r = Test-LPReadiness -Snapshot $snap -Selection $std
Assert ($r.CanApply -and @($r.Items | Where-Object { $_.Id -eq 'lockpack' -and $_.State -eq 'Warn' }).Count -eq 1) 'Windows 11 + LXP-only: warning only'

# Lock screen not selected but an offline user is: reference is restored
$sel2 = New-LPSelection -DisplayLanguage 'en-US' -RegionalFormat 'de-CH' -Keyboards @('00000807') -TargetIds @('user:S-1-5-21-1-2-3-1002')
$snap = New-FakeSnapshot
$r = Test-LPReadiness -Snapshot $snap -Selection $sel2
$plan = New-LPPlan -Snapshot $snap -Selection $sel2 -Readiness $r
Assert (Eq (@($plan.Steps | ForEach-Object Kind)) @('RemoteKeyboard', 'Reference', 'User', 'RestoreReference')) 'offline user only: reference + restore of the lock screen'
Assert (@($r.Items | Where-Object { $_.Id -eq 'reference' }).Count -eq 1) 'readiness explains the temporary reference'

# Nothing selected
$none = New-LPSelection -DisplayLanguage 'en-US' -RegionalFormat 'de-CH' -Keyboards @('00000807') -TargetIds @() -BlockRemoteKeyboard $false
$r = Test-LPReadiness -Snapshot (New-FakeSnapshot) -Selection $none
Assert (-not $r.CanApply -and -not $r.CanApplyReadyParts) 'nothing selected cannot be applied'

# Uninstall option
$u = New-LPSelection -DisplayLanguage 'en-US' -RegionalFormat 'de-CH' -Keyboards @('00000807') -TargetIds @('lockscreen') -UninstallOthers $true
$snap = New-FakeSnapshot -Installed @('en-US', 'de-DE', 'fr-FR') -Full @('en-US', 'de-DE', 'fr-FR')
$plan = New-LPPlan -Snapshot $snap -Selection $u -Readiness (Test-LPReadiness -Snapshot $snap -Selection $u)
$un = @($plan.Steps | Where-Object { $_.Kind -eq 'Uninstall' })[0]
Assert ((Eq $un.Languages @('de-DE', 'fr-FR')) -and -not (@($un.Languages) -contains 'en-US')) 'uninstall never removes the display language'
$r = Test-LPReadiness -Snapshot $snap -Selection $u
$ui = @($r.Items | Where-Object { $_.Id -eq 'uninstall' })[0]
Assert ($ui.State -eq 'Warn' -and $ui.Title -like '*UNINSTALLED*German (Germany) `[de-DE`]*French (France) `[fr-FR`]*' -and $r.CanApply) 'uninstall is a warning naming the packs, not a blocker'
Assert ((Get-LPPlanSummaryText -Plan $plan -Snapshot $snap) -match 'UNINSTALLS these display language packs.*de-DE') 'confirmation names the packs to uninstall'
$snapNoUn = New-FakeSnapshot -Installed @('en-US', 'de-DE') -Full @('en-US', 'de-DE')
$snapNoUn.Capabilities.UninstallLanguage = $false
$r = Test-LPReadiness -Snapshot $snapNoUn -Selection $u
$plan = New-LPPlan -Snapshot $snapNoUn -Selection $u -Readiness $r
Assert ($r.CanApply -and @($r.Items | Where-Object { $_.Id -eq 'uninstall' -and $_.State -eq 'Warn' }).Count -eq 1 -and @($plan.Steps | Where-Object { $_.Kind -eq 'Uninstall' }).Count -eq 0 -and $plan.Executable) 'without Uninstall-Language: warning, the rest is applied, no uninstall step'
$r = Test-LPReadiness -Snapshot (New-FakeSnapshot -Installed @('en-US') -Full @('en-US')) -Selection $u
Assert (@($r.Items | Where-Object { $_.Id -eq 'uninstall' -and $_.State -eq 'OK' -and $_.Title -like '*en-US is the only*' }).Count -eq 1) 'no other packs: OK'
Assert ((Format-LPLanguageNames @('en-GB', 'de-CH')) -eq 'English (United Kingdom) [en-GB], German (Switzerland) [de-CH]') 'language names for the UI'
$snapSys = New-FakeSnapshot -Installed @('en-US', 'de-DE', 'fr-FR') -Full @('en-US', 'de-DE', 'fr-FR') -SysUi 'de-DE'
Assert ((Eq @(Get-LPOtherLanguagePacks -Snapshot $snapSys -DisplayLanguage 'en-US' -KeepSystemUILanguage $true) @('fr-FR')) -and (Eq @(Get-LPOtherLanguagePacks -Snapshot $snapSys -DisplayLanguage 'en-US' -KeepSystemUILanguage $false) @('de-DE', 'fr-FR'))) 'system UI language kept when the lock screen is not a target'

# ------------------------------------------------------------------------------------------------
Write-Host 'Compliance and risks'
$good = New-FakeState -Langs @('en-US') -Tips @{ 'en-US' = @('0409:00000807') } -Ui 'en-US' -Fmt 'de-CH' -Geo 223 -PreloadTips @('0409:00000807') -Sync 0
Assert (@(Test-LPStateCompliance -State $good -Selection $std -Kind 'User').Count -eq 0) 'compliant state has no issues'
$badState = New-FakeState -Langs @('de-CH', 'en-US') -Tips @{ 'de-CH' = @('0807:00000807'); 'en-US' = @('0409:00000409') } -Ui 'en-US' -Fmt 'de-CH' -Geo 223 -PreloadTips @('0807:00000807', '0409:00000409')
Assert (@(Test-LPStateCompliance -State $badState -Selection $std -Kind 'User').Count -ge 3) 'non-compliant state lists issues'
$risky = New-FakeState -Langs @('de-CH') -Tips @{ 'de-CH' = @('0807:00000807') } -Ui 'en-US' -Fmt 'de-CH' -Geo 223 -PreloadTips @('0807:00000807', '0409:00000409') -Hidden @('0409:00000409')
$risks = @(Get-LPRisks -State $risky -Kind 'User' -LockState $badState -SystemUILanguage 'en-US' -Layouts @())
Assert (@($risks | Where-Object { $_ -like '*re-adds it WITH ITS DEFAULT KEYBOARD*' }).Count -eq 1) 'risk: display language not in list'
Assert (@($risks | Where-Object { $_ -like 'Hidden layouts*' }).Count -eq 1) 'risk: hidden layouts'
Assert (@($risks | Where-Object { $_ -like 'The lock screen has layouts*' }).Count -eq 1) 'risk: lock screen layouts pulled into session'
Assert (@($risks | Where-Object { $_ -like 'Language settings sync*' }).Count -eq 1) 'risk: sync'
$lines = Get-LPStatusLines -Snapshot (New-FakeSnapshot) -Selection $std
Assert (@($lines | Where-Object { $_.Level -eq 'Risk' }).Count -gt 0) 'status shows re-add risks'
Assert ((Format-LPReportText $lines).Length -gt 100) 'status renders as text'

# ------------------------------------------------------------------------------------------------
Write-Host 'Install errors'
$codes = Get-LPHResults "Install-Language : Failed. HRESULT 0x800F0954`nother -2146498220"
Assert (Eq $codes @('0x800f0954')) 'HRESULT parsed from hex and decimal'
$e = Get-LPInstallErrorExplanation -Codes $codes -Tag 'en-US' -Build 19045
Assert ($e.Code -eq '0x800f0954' -and (@($e.Steps) -join ' ') -match 'Specify settings for optional component installation and component repair') '0x800f0954 explained with the GPO'
$e = Get-LPInstallErrorExplanation -Codes @() -Tag 'en-US' -Build 19045
Assert ((@($e.Steps) -join ' ') -match 'Add a language') 'unknown error still gives manual steps'

# ------------------------------------------------------------------------------------------------
Write-Host 'Presets'
$pr = Get-LPPresets -Path (Join-Path $PSScriptRoot '..\presets.json')
$s = Find-LPPreset $pr.Presets 'Standard'
Assert ($s -and $s.displayLanguage -eq 'en-US' -and $s.regionalFormat -eq 'de-CH' -and $s.geoId -eq 223 -and (Eq $s.keyboards @('00000807'))) 'presets.json Standard = en-US / de-CH / 223 / 00000807'
Assert (@($pr.Warnings).Count -eq 0) 'presets.json has no warnings'
Assert (@($pr.Presets | Where-Object { $_.uninstallOtherLanguages -ne $true }).Count -eq 0) 'shipped presets uninstall the other language packs'
$tmp = [IO.Path]::GetTempFileName()
'{ "presets": [ { "name": "Keep", "displayLanguage": "en-US", "regionalFormat": "de-CH", "keyboards": ["00000807"], "uninstallOtherLanguages": false }, { "name": "Default", "displayLanguage": "en-US", "regionalFormat": "de-CH", "keyboards": ["00000807"] }, { "name": "Bad", "displayLanguage": "en-US", "regionalFormat": "de-CH", "keyboards": ["00000807"], "uninstallOtherLanguages": "yes" } ] }' | Set-Content -LiteralPath $tmp
$pr = Get-LPPresets -Path $tmp
Assert ((Find-LPPreset $pr.Presets 'Keep').uninstallOtherLanguages -eq $false -and (Find-LPPreset $pr.Presets 'Default').uninstallOtherLanguages -eq $true -and -not (Find-LPPreset $pr.Presets 'Bad') -and (Find-LPPreset $pr.Presets 'Standard').uninstallOtherLanguages -eq $true) 'uninstallOtherLanguages: false respected, default true, non-boolean rejected'
Remove-Item -LiteralPath $tmp
$tmp = [IO.Path]::GetTempFileName()
'{ "presets": [ { "name": "Broken", "displayLanguage": "en-US", "regionalFormat": "de-CH", "keyboards": ["807"] } ] }' | Set-Content -LiteralPath $tmp
$pr = Get-LPPresets -Path $tmp
Assert ((Find-LPPreset $pr.Presets 'Standard') -and -not (Find-LPPreset $pr.Presets 'Broken') -and @($pr.Warnings).Count -eq 1) 'invalid preset skipped, built-in Standard used'
Remove-Item -LiteralPath $tmp

# ------------------------------------------------------------------------------------------------
Write-Host 'Catalogs, worker'
$cat = @(Get-LPDisplayLanguageCatalog)
Assert ($cat.Count -ge 100 -and @($cat | Where-Object { $_.Type -eq 'LP' }).Count -eq 38) "display language catalog: $($cat.Count) entries, 38 full packs"
Assert (@($cat | Group-Object Tag | Where-Object { $_.Count -gt 1 }).Count -eq 0) 'no duplicate tags'
$wt = Get-LPWorkerScriptText
Assert ($wt -match 'function Get-LPPreloadPlan' -and $wt -match 'function ConvertFrom-LPTip' -and $wt -match 'function Sync-LPLanguageBackup' -and $wt -match 'function Clear-LPCtfLeftovers' -and $wt -match 'function Read-LPRegTree' -and $wt -notmatch '#__LP_HELPERS__') 'worker contains the helper functions'
$wcalls = @([System.Management.Automation.Language.Parser]::ParseInput($wt, [ref]$null, [ref]$null).FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() } | Where-Object { $_ -like '*-LP*' } | Select-Object -Unique)
$wdefs = @([regex]::Matches($wt, '(?m)^function ([\w-]+)') | ForEach-Object { $_.Groups[1].Value })
Assert (@($wcalls | Where-Object { $wdefs -notcontains $_ }).Count -eq 0) ('every engine function the worker calls is inside the worker (missing: ' + (@($wcalls | Where-Object { $wdefs -notcontains $_ }) -join ', ') + ')')
$we = $null; $wtok = $null
[void][System.Management.Automation.Language.Parser]::ParseInput($wt, [ref]$wtok, [ref]$we)
Assert (@($we).Count -eq 0) 'generated worker parses'
$wa = [System.Management.Automation.Language.Parser]::ParseInput($wt, [ref]$wtok, [ref]$we)
$cmdNames = @($wa.FindAll({ param($n) $n -is [System.Management.Automation.Language.CommandAst] }, $true) | ForEach-Object { $_.GetCommandName() })
Assert (Eq (@('Set-WinUserLanguageList', 'Set-WinDefaultInputMethodOverride', 'Set-WinUILanguageOverride', 'Set-Culture', 'Set-WinHomeLocation') | Where-Object { $cmdNames -contains $_ }) @('Set-WinUserLanguageList', 'Set-WinDefaultInputMethodOverride', 'Set-WinUILanguageOverride', 'Set-Culture', 'Set-WinHomeLocation')) 'worker runs the full recipe'

# Worker bootstrap, report channel and failure diagnosis (in-session step on a managed device)
$boot = Get-LPWorkerBootstrap -OutDir "C:\ProgramData\LanguageProfile\Jobs\a'b\out" -WorkerPath 'C:\x\worker.ps1' -JobDir 'C:\x' -JobKey 'Software\LanguageProfile\Jobs\abc'
$be = $null; $bt = $null
$bast = [System.Management.Automation.Language.Parser]::ParseInput($boot, [ref]$bt, [ref]$be)
Assert (@($be).Count -eq 0 -and $boot -match "a''b" -and $boot -match [regex]::Escape("HKCU:\Software\LanguageProfile\Jobs\abc")) 'bootstrap parses, quotes paths, reports to HKCU'
$methodCalls = @($bast.FindAll({ param($n) $n -is [System.Management.Automation.Language.InvokeMemberExpressionAst] }, $true) | ForEach-Object { $_.Extent.Text })
Assert ((Eq $methodCalls @('[scriptblock]::Create((Get-Content -LiteralPath ''C:\x\worker.ps1'' -Raw -Encoding UTF8))'))) 'bootstrap makes no .NET calls before checking the language mode (works in Constrained Language Mode)'
$mk = { param($Started, $BootstrapError, $WorkerLog) [pscustomobject]@{ Started = $Started; BootstrapError = $BootstrapError; WorkerLog = $WorkerLog; Result = $null } }
$f = Get-LPWorkerFailure -Markers (& $mk $null $null $null) -Label 'PC\u' -TaskResult 'ended with result 0x00000001'
Assert ($f.Reason -like '*did not start*' -and -not $f.WorkerStarted) 'no marker: PowerShell did not start / was stopped'
$f = Get-LPWorkerFailure -Markers (& $mk 'started 2026-10-09T16:56:10 mode=ConstrainedLanguage' $null $null) -Label 'PC\u'
Assert ($f.Reason -like '*ConstrainedLanguage*' -and $f.LanguageMode -eq 'ConstrainedLanguage') 'Constrained Language Mode recognized'
$f = Get-LPWorkerFailure -Markers (& $mk 'started 2026-10-09T16:56:10 mode=FullLanguage' 'This script contains malicious content and has been blocked by your antivirus software.' $null) -Label 'PC\u'
Assert ($f.Reason -like '*antivirus / AMSI*') 'antivirus block recognized'
$f = Get-LPWorkerFailure -Markers (& $mk 'started 2026-10-09T16:56:10 mode=FullLanguage' $null "16:56:12 Step: Language list (Set-WinUserLanguageList)`n16:56:20 Step: Text input leftovers (CTF)") -Label 'PC\u'
Assert ($f.Reason -like '*stopped before it finished*Text input leftovers*' -and $f.WorkerStarted) 'worker stopped mid-way recognized, last step named'

# Report channel: registry first, files second
$tmpOut = Join-Path ([IO.Path]::GetTempPath()) ('lpfail-' + [guid]::NewGuid().ToString('N'))
$null = New-Item -ItemType Directory -Path $tmpOut
Set-Content -LiteralPath (Join-Path $tmpOut 'started.txt') -Value 'started X mode=FullLanguage'
$reg = [FakeKey]::new([FakeNode]::new())
$m = Read-LPWorkerMarkers -OutDir $tmpOut -Base $reg -RegPath 'S-1\Software\LanguageProfile\Jobs\abc'
Assert ($m.Started -eq 'started X mode=FullLanguage' -and -not $m.Result) 'markers fall back to the job folder'
$jk = $reg.CreateSubKey('S-1\Software\LanguageProfile\Jobs\abc')
$jk.SetValue('Started', 'started Y mode=FullLanguage', 'String')
$jk.SetValue('Log', [string[]]@('l1', 'l2'), 'MultiString')
$jk.SetValue('Result', '{"Success":true}', 'String')
$m = Read-LPWorkerMarkers -OutDir $tmpOut -Base $reg -RegPath 'S-1\Software\LanguageProfile\Jobs\abc'
Assert ($m.Started -like 'started Y*' -and $m.WorkerLog -eq "l1`nl2" -and ($m.Result | ConvertFrom-Json).Success) 'markers read from the account''s registry first'
Remove-LPJobFolder $tmpOut
Assert (-not (Test-Path -LiteralPath $tmpOut)) 'job folder removed'

# Dynamic scoping that Use-LPHive relies on (scriptblock sees the caller's locals inside the module)
$m = New-Module -ScriptBlock {
    function Invoke-Inner { param([scriptblock]$Action) & $Action 'x' }
    function Invoke-Outer { $local = 'seen'; Invoke-Inner -Action { param($a) "$a-$local" } }
}
Assert ((& $m { Invoke-Outer }) -eq 'x-seen') 'module scriptblock sees caller locals (Use-LPHive pattern)'

# ------------------------------------------------------------------------------------------------
Write-Host 'Real registry data (Windows 11 25H2, tests/fixtures) in a fake registry'
$fx = [IO.File]::ReadAllText((Join-Path $PSScriptRoot 'fixtures\win11-25h2-registry.json')) | ConvertFrom-Json
function New-FakeHive($Entries) {
    $root = [FakeKey]::new([FakeNode]::new())
    foreach ($e in @($Entries)) {
        $k = $root.CreateSubKey([string]$e.p)
        if (-not $e.PSObject.Properties['k']) { continue }
        switch ([string]$e.k) {
            'DWord' { $d = [int]$e.d }
            'QWord' { $d = [long]$e.d }
            'MultiString' { $d = [string[]]@($e.d) }
            'Binary' { $d = [Convert]::FromBase64String([string]$e.d) }
            default { $d = [string]$e.d }
        }
        $k.SetValue([string]$e.n, $d, [string]$e.k)
    }
    return $root
}
function Get-FakeDump($Key, [string]$Prefix = '') {
    $lines = New-Object System.Collections.Generic.List[string]
    foreach ($n in ($Key.GetValueNames() | Sort-Object)) { $v = $Key.GetValue($n); if ($v -is [array]) { $v = ($v -join ';') }; $lines.Add("$Prefix | $n | $($Key.Node.Kinds[$n]) | $v") }
    foreach ($s in ($Key.GetSubKeyNames() | Sort-Object)) { $lines.Add("$Prefix\$s\"); foreach ($l in (Get-FakeDump $Key.OpenSubKey($s) "$Prefix\$s")) { $lines.Add($l) } }
    return $lines.ToArray()
}
$layouts = (New-FakeSnapshot).KeyboardLayouts
$en = [int]0x409

# The user's state before: en-CH (no LCID -> transient 0x2000) with Swiss German, en-US display, US keyboard in the backup
$h = New-FakeHive $fx.userBefore
$st = Get-LPHiveState -Base $h -Root '' -Layouts $layouts
Assert ((Eq $st.Languages @('en-CH')) -and $st.LangIds['en-CH'] -eq 0x2000) 'real data: en-CH uses transient language ID 0x2000'
Assert (Eq $st.Tips @('2000:00000807')) 'real data: Swiss German on en-CH = 2000:00000807'
Assert ((Eq $st.PreloadTips @('2000:00000807')) -and @($st.Hidden).Count -eq 0) 'real data: Preload 00002000 + Substitute -> 00000807 resolved'
Assert ((Eq $st.BackupLanguages @('en-US')) -and (Eq $st.BackupTips @('0409:00000409'))) 'real data: backup still holds en-US with the US keyboard'
Assert ((@($st.CtfForeignLangIds) -contains 0x809) -and (@($st.CtfForeignLangIds) -contains 0x409)) 'real data: CTF leftovers for en-GB (0x809) and en-US detected'
$risks = @(Get-LPRisks -State $st -Kind 'User' -SystemUILanguage 'en-US' -Layouts $layouts)
Assert (@($risks | Where-Object { $_ -like '*re-adds it WITH ITS DEFAULT KEYBOARD*' }).Count -eq 1) 'real data: en-US display not in list -> re-add risk'
Assert (@($risks | Where-Object { $_ -like "Windows' backup of the language list*US*" }).Count -eq 1) 'real data: backup with US keyboard -> risk'
Assert (@($risks | Where-Object { $_ -like 'Text input settings (CTF)*en-GB*' }).Count -eq 1) 'real data: CTF leftover en-GB -> risk'

$std = New-LPSelection -DisplayLanguage 'en-US' -RegionalFormat 'de-CH' -GeoId 223 -Keyboards @('00000807') -TargetIds @('lockscreen', 'newusers')

# What Windows' recipe alone leaves behind in the user's hive, then the tool's extra cleanup
$h = New-FakeHive $fx.userAfterRecipe
$st = Get-LPHiveState -Base $h -Root '' -Layouts $layouts
Assert ($st.UILanguage -eq 'en-US' -and $st.UILanguageOverride -eq 'en-US') 'real data: display language read from User Profile\WindowsOverride'
Assert ((Eq $st.Preload @('00000409')) -and $st.Substitutes['00000409'] -eq '00000807' -and (Eq $st.PreloadTips @('0409:00000807'))) 'real data: Windows writes Preload 00000409 + Substitute 00000409 -> 00000807'
$iss = @(Test-LPStateCompliance -State $st -Selection $std -Kind 'User')
Assert ((@($iss | Where-Object { $_ -like 'language list backup*' }).Count -eq 1) -and (@($iss | Where-Object { $_ -like 'text input (CTF)*' }).Count -eq 1) -and (@($iss | Where-Object { $_ -like 'regional format follows the display language*' }).Count -eq 1) -and $iss.Count -eq 3) "real data: after Windows' recipe only backup, CTF and the format switch differ ($($iss -join ' / '))"
Assert (@(Get-LPRisks -State $st -Kind 'User' -SystemUILanguage 'en-US' -Layouts $layouts | Where-Object { $_ -like 'The regional format de-CH follows the display language*en-US*' }).Count -eq 1) 'real data: format de-CH that follows display language en-US -> risk'
Assert (@(Get-LPStateLines -State $st -Layouts $layouts -SystemUILanguage 'en-US' | Where-Object { $_.Text -like 'Regional format:*de-CH*follows the display language*' }).Count -eq 1) 'status says the format follows the display language'
Assert (@(Get-LPTargetChangeLines -State $st -Selection $std -Layouts $layouts -Kind 'User' -SystemUILanguage 'en-US' | Where-Object { $_.Level -eq 'Set' -and $_.Text -like 'Keep the regional format*' }).Count -eq 1) 'preview shows that the format will be kept'
# The worker's "keep the regional format" step (Set-WinCultureFromLanguageListOptOut + registry value)
$h.CreateSubKey('Control Panel\International\User Profile').SetValue('UserLocaleFromLanguageProfileOptOut', 1, 'DWord')
$pp = Get-LPPreloadPlan -DesiredTips $std.Tips -Preload $st.Preload -Substitutes $st.Substitutes
Assert ((Eq $pp.Preload @('00000409')) -and $pp.Substitutes['00000409'] -eq '00000807' -and @($pp.Removed).Count -eq 0) "Preload cleanup keeps Windows' own entry"
$removed = @(Clear-LPCtfLeftovers -Base $h -Root '' -LangIds @($en))
Assert ((@($removed | Where-Object { $_ -like '*AssemblyItem\0x00000809' }).Count -eq 1) -and (@($removed | Where-Object { $_ -like '*AssemblyItem\0x00002000' }).Count -eq 1)) 'CTF cleanup removes en-GB and the old en-CH entries'
Assert (Sync-LPLanguageBackup -Base $h -Root '') 'backup sync ran'
$st = Get-LPHiveState -Base $h -Root '' -Layouts $layouts
Assert (@(Test-LPStateCompliance -State $st -Selection $std -Kind 'User').Count -eq 0) 'real data: user compliant after recipe + backup sync + CTF cleanup'
Assert (@(Get-LPStateLines -State $st -Layouts $layouts -SystemUILanguage 'en-US' | Where-Object { $_.Text -like 'Regional format:*de-CH*kept when the display language changes*' }).Count -eq 1) 'status says the format is kept'
Assert (-not $h.OpenSubKey('Control Panel\International\User Profile System Backup').GetValue('WindowsOverride')) 'backup does not get the override values'
Assert (@(Clear-LPCtfLeftovers -Base $h -Root '' -LangIds @($en)).Count -eq 0) 'CTF cleanup is idempotent'

# Lock screen: SYSTEM recipe result -> cleanup -> reference -> copied into the real Default profile
$lock = New-FakeHive $fx.lockAfterSystemRecipe
$st = Get-LPHiveState -Base $lock -Root '' -Layouts $layouts
Assert ((Eq $st.BackupLanguages @('en-CH', 'en-US')) -and (@($st.BackupTips) -contains '0409:00000409')) "real data: lock screen backup still has en-CH + US keyboard after Windows' recipe"
$null = Clear-LPCtfLeftovers -Base $lock -Root '' -LangIds @($en)
$null = Sync-LPLanguageBackup -Base $lock -Root ''
$lock.CreateSubKey('Control Panel\International\User Profile').SetValue('UserLocaleFromLanguageProfileOptOut', 1, 'DWord')
$st = Get-LPHiveState -Base $lock -Root '' -Layouts $layouts
Assert (@(Test-LPStateCompliance -State $st -Selection $std -Kind 'LockScreen' -SystemUILanguage 'en-US').Count -eq 0) 'real data: lock screen reference compliant'
$reference = @(Get-LPLanguageKeySet | ForEach-Object { Get-LPKeySnapshot -Base $lock -Root '' -Spec $_ })

$def = New-FakeHive $fx.defaultProfileBefore
$defBefore = Get-FakeDump $def
$snapJson = @((@(Get-LPLanguageKeySet) + @(Get-LPSyncKeySpec)) | ForEach-Object { Get-LPKeySnapshot -Base $def -Root '' -Spec $_ }) | ConvertTo-Json -Depth 40
$st = Get-LPHiveState -Base $def -Root '' -Layouts $layouts
Assert ((@($st.CtfForeignLangIds) -contains 0x809) -and (Eq $st.PreloadTips @('0409:00000807', '0409:00000409'))) 'real data: Default profile has en-GB CTF leftover and the US keyboard'
Copy-LPReferenceToHive -Base $def -Root '' -Reference $reference -DisableSync $true
$st = Get-LPHiveState -Base $def -Root '' -Layouts $layouts
Assert (@(Test-LPStateCompliance -State $st -Selection $std -Kind 'NewUsers').Count -eq 0) "real data: Default profile compliant after the copy ($(@(Test-LPStateCompliance -State $st -Selection $std -Kind 'NewUsers') -join ' / '))"
Assert ($def.OpenSubKey('Control Panel\Desktop').GetValue('WallPaper') -eq 'C:\Windows\Web\Wallpaper\Windows\img0.jpg') 'copy leaves other Control Panel\Desktop values alone'
Assert (Eq ($def.OpenSubKey('Control Panel\Desktop').GetValue('PreferredUILanguagesPending')) @('en-US')) 'copy sets the pending display language'
$intlSubs = @($def.OpenSubKey('Control Panel\International').GetSubKeyNames())
Assert ((@($intlSubs | Where-Object { $_ -match '^[^\x00-\x7F]+$' }).Count -eq 1)) 'copy leaves the calendar subkey of International alone'

# Restore from the JSON manifest form brings the Default profile back exactly
$snaps = @($snapJson | ConvertFrom-Json)
foreach ($sn in $snaps) { Set-LPKeyFromSnapshot -Base $def -Root '' -Snapshot $sn }
$defAfter = Get-FakeDump $def
$diff = @(Compare-Object $defBefore $defAfter)
$diff | Select-Object -First 10 | ForEach-Object { Write-Host ("    " + $_.SideIndicator + " " + $_.InputObject) }
Assert ($diff.Count -eq 0) "restore from manifest JSON is exact ($($diff.Count) differences)"
$lines = Get-LPStateLines -State (Get-LPHiveState -Base (New-FakeHive $fx.userBefore) -Root '' -Layouts $layouts) -Layouts $layouts -SystemUILanguage 'en-US'
Assert (@($lines | Where-Object { $_.Text -like 'List backup:*US*' }).Count -eq 1 -and @($lines | Where-Object { $_.Text -like 'Text input (CTF):*en-GB*' }).Count -eq 1) 'status shows the backup and CTF entries'

# The copy pins the regional format even when the reference doesn't carry the switch
$blank = [FakeKey]::new([FakeNode]::new())
Copy-LPReferenceToHive -Base $blank -Root '' -Reference @() -DisableSync $false
Assert ([int]$blank.OpenSubKey('Control Panel\International\User Profile').GetValue('UserLocaleFromLanguageProfileOptOut') -eq 1) 'copy keeps the regional format (opt-out = 1) even without it in the reference'
$wtk = Get-LPWorkerScriptText
$iOpt = $wtk.IndexOf('Set-WinCultureFromLanguageListOptOut -OptOut $true')
$iList = $wtk.IndexOf('Set-WinUserLanguageList -LanguageList')
Assert ($iOpt -gt 0 -and $iList -gt $iOpt -and $wtk.IndexOf("Keep the regional format (check)") -gt $wtk.IndexOf('Set-Culture -CultureInfo')) 'worker keeps the format before the list changes and checks it again after Set-Culture'

# ------------------------------------------------------------------------------------------------
Write-Host 'Data folder trust (C:\ProgramData\LanguageProfile)'
$rule = { param($sid, $rights, $allow = $true) [pscustomobject]@{ Sid = $sid; Rights = [int64]$rights; Allow = $allow } }
$ok = @((& $rule 'S-1-5-18' 0x1F01FF), (& $rule 'S-1-5-32-544' 0x1F01FF))
Assert ($null -eq (Get-LPDataRootProblem -OwnerSid 'S-1-5-32-544' -Rules $ok -IsLink $false -AdminSids @())) 'SYSTEM + Administrators only, owned by Administrators: trusted'
Assert ((Get-LPDataRootProblem -OwnerSid 'S-1-5-32-544' -Rules $ok -IsLink $true -AdminSids @()) -like '*link*') 'a link in its place is not trusted'
Assert ((Get-LPDataRootProblem -OwnerSid 'S-1-5-21-1-2-3-1104' -Rules $ok -IsLink $false -AdminSids @()) -like '*owned by S-1-5-21-1-2-3-1104*') 'a folder a standard user created first is not trusted'
Assert ($null -eq (Get-LPDataRootProblem -OwnerSid 'S-1-5-21-1-2-3-2001' -Rules $ok -IsLink $false -AdminSids @('S-1-5-21-1-2-3-2001'))) 'owned by an administrator account: trusted'
Assert ((Get-LPDataRootProblem -OwnerSid 'S-1-5-32-544' -Rules ($ok + (& $rule 'S-1-5-32-545' 0x6)) -IsLink $false -AdminSids @()) -like '*S-1-5-32-545 can change it*') 'Users with create files/folders (ProgramData default inheritance): not trusted'
Assert ($null -eq (Get-LPDataRootProblem -OwnerSid 'S-1-5-32-544' -Rules ($ok + (& $rule 'S-1-5-32-545' 0x1200A9)) -IsLink $false -AdminSids @())) 'Users with read and execute only: trusted'
Assert ($null -eq (Get-LPDataRootProblem -OwnerSid 'S-1-5-32-544' -Rules ($ok + (& $rule 'S-1-3-0' 0x10000000)) -IsLink $false -AdminSids @())) 'CREATOR OWNER (applies to sub-items only): ignored'
Assert ($null -eq (Get-LPDataRootProblem -OwnerSid 'S-1-5-32-544' -Rules ($ok + (& $rule 'S-1-1-0' 0x1F01FF $false)) -IsLink $false -AdminSids @())) 'a deny entry does not make it untrusted'
Assert ((Get-LPDataRootProblem -OwnerSid 'S-1-5-32-544' -Rules ($ok + (& $rule 'S-1-1-0' 0x40000000)) -IsLink $false -AdminSids @()) -like '*S-1-1-0*') 'Everyone with generic write: not trusted'

# ------------------------------------------------------------------------------------------------
Write-Host 'Launch from a network folder'
foreach ($fn in 'ConvertTo-LPQuotedArg', 'Get-LPForwardArgs', 'Test-LPNetworkPath', 'Get-LPSha256', 'Get-LPLaunchBootstrap') {
    $fnDef = $ast.Find({ param($n) $n -is [System.Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq $fn }, $false)
    . ([scriptblock]::Create($fnDef.Extent.Text))
}
Assert ((Test-LPNetworkPath '\\srv\share\LP\LanguageProfile.ps1') -and -not (Test-LPNetworkPath '\\?\C:\LP\x.ps1') -and -not (Test-LPNetworkPath '')) 'UNC paths are network paths'
$bytes = [Text.Encoding]::UTF8.GetBytes('abc')
Assert ((Get-LPSha256 $bytes) -eq 'BA7816BF8F01CFEA414140DE5DAE2223B00361A396177A9CB410FF61F20015AD') 'SHA-256 helper'
$hashes = [ordered]@{ 'LanguageProfile.ps1' = 'AA'; 'presets.json' = 'BB' }
$fwd = @(Get-LPForwardArgs @{ Preset = 'Standard'; Gui = [System.Management.Automation.SwitchParameter]$true }) + '-Elevated' + '-LaunchedFrom' + "\\srv\it's share"
$lb = Get-LPLaunchBootstrap -StageDir "C:\Users\o'neil\AppData\Local\Temp\LanguageProfile-Launch" -Hashes $hashes -ForwardArgs $fwd -Gui $true
$le = $null; $lt = $null
$lba = [System.Management.Automation.Language.Parser]::ParseInput($lb, [ref]$lt, [ref]$le)
Assert (@($le).Count -eq 0) 'launch bootstrap parses'
$inv = $lba.Find({ param($n) $n -is [System.Management.Automation.Language.CommandAst] -and $n.InvocationOperator -eq 'Ampersand' }, $true)
$invArgs = @($inv.CommandElements | Select-Object -Skip 1 | ForEach-Object { if ($_ -is [System.Management.Automation.Language.CommandParameterAst]) { '-' + $_.ParameterName } else { $_.SafeGetValue() } })
Assert ((@($invArgs) -contains '-Elevated') -and (@($invArgs) -contains '-Gui') -and (@($invArgs) -contains 'Standard') -and (@($invArgs) -contains "\\srv\it's share")) "launch bootstrap forwards the arguments ($($invArgs -join ' | '))"
Assert ($lb -match [regex]::Escape("'C:\Users\o''neil\AppData\Local\Temp\LanguageProfile-Launch'") -and $lb -match "'presets.json' = 'BB'") 'launch bootstrap quotes the stage folder and carries the hashes'
Assert ($lb.IndexOf('-ne $files[$f]') -gt 0 -and $lb.IndexOf('-ne $files[$f]') -lt $lb.IndexOf("& (Join-Path `$dst 'LanguageProfile.ps1')")) 'launch bootstrap checks the hashes before it runs the copy'
Assert ($lb -match 'SetAccessRuleProtection\(\$true' -and $lb -match "'S-1-5-32-544'" -and $lb -notmatch 'S-1-5-32-545') 'launch copy is in a folder only SYSTEM and Administrators can write to'
$long = Get-LPLaunchBootstrap -StageDir ('C:\' + ('x' * 240)) -Hashes $hashes -ForwardArgs (@($fwd) + '-Target' + ('y' * 400)) -Gui $false
Assert ([Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($long)).Length -lt 30000) 'encoded launch command fits on a command line'

Write-Host ''
Write-Host ("{0} passed, {1} failed" -f $script:pass, $script:fail) -ForegroundColor $(if ($script:fail) { 'Red' } else { 'Green' })
if ($script:fail) { exit 1 }
exit 0
