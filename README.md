# Language Profile

A Windows tool that standardizes language settings on a PC. An admin picks exactly one display
language, one regional format and one or more keyboard layouts. The tool:

- installs what is missing (the display language pack);
- applies the choice to the selected user accounts, the lock/welcome screen (and system accounts)
  and the new-user template;
- removes every other language and keyboard from those places;
- stops Windows from adding layouts back.

**New to the tool?** Read the user guide [GUIDE.md](GUIDE.md): what it does, how to use it, what to keep
in mind. This README is the technical reference.

> **Status: partly verified on Windows.** Verified on a Windows 11 Enterprise 25H2 (build 26200) company device:
>
> - the read-only Status and Preview;
> - the engine tests, in Windows PowerShell 5.1;
> - the registry diff, including running the recipe as SYSTEM for the lock screen. The results are below.
>
> - a first full Apply: lock screen and new users verified. The in-session step for the signed-in user failed on
>   a managed device, and the fallback for that case was added afterwards.
>
> The acceptance tests in [`tests/VM-TestPlan.md`](tests/VM-TestPlan.md) are still open.
> The Status tab and the readiness check are read-only; Apply changes settings for the selected accounts.

## Files

| File | Purpose |
|---|---|
| `LanguageProfile.cmd` | Launcher. Double-click for the GUI, or pass parameters for unattended mode. Uses 64-bit Windows PowerShell 5.1 even when started from a 32-bit process (Intune/SCCM). |
| `LanguageProfile.ps1` | The tool. It contains the engine (no UI), the worker that runs inside a target account, the WPF front-end and the CLI. |
| `presets.json` | Presets. IT can add more without touching code. |
| `tools/Capture-RegistryDiff.cmd` / `.ps1` | Diffs the registry before and after a change, to confirm which keys Windows writes. Scenarios 1-4 run the recipe and change settings (**VM only**). Scenarios 5 and 6 only read: 5 = a change you make in Settings, 6 = wait until the regional format changes on its own. Double-click the `.cmd` and pick a scenario; output goes to `C:\Users\Public\Documents\LanguageProfile-Diff`. |
| `tests/Engine.Tests.ps1`, `tests/Lint-PS51.ps1`, `tests/fixtures/` | Unit tests and static checks. They run in `pwsh` on any OS; the engine tests also run in Windows PowerShell 5.1. |
| `tests/VM-TestPlan.md` | Acceptance tests for the "done means" list. |

Requirements:
- Windows 10 22H2, or Windows 11 23H2/24H2/25H2.
- Windows PowerShell 5.1. The tool refuses to run in PowerShell 7, where the International module misbehaves.
- No installs and no external modules.

## Security and transparency

Language Profile is a plain-text Windows PowerShell 5.1 script. It uses only components built into
Windows, installs nothing, downloads nothing itself and sends no data anywhere.

**What it is made of:** `LanguageProfile.ps1` (the tool, readable, unsigned), `LanguageProfile.cmd`
(launcher) and `presets.json` (data, no code). No third-party software, modules or binaries.

**Windows components it uses:**
- Windows PowerShell 5.1 and .NET Framework (the window is WPF).
- Microsoft's language cmdlets:
  - International module: `Set-WinUserLanguageList`, `Set-Culture`, `Set-WinHomeLocation`, ...;
  - LanguagePackManagement: `Install-Language`, `Uninstall-Language`, `Set-SystemPreferredUILanguage`;
  - DISM `Add-WindowsPackage`, only with a local language pack folder.
- Task Scheduler (ScheduledTasks module) and CIM/WMI: `Win32_OperatingSystem`, and `Win32_Process` to
  see who owns `explorer.exe`, i.e. who is signed in.
- `reg.exe` (load, unload and export registry hives), `icacls.exe` (permissions of its job folders) and
  `notepad.exe` (the "Open log" button).

**What it does not do:**
- install software, services or drivers, or create anything that starts with Windows;
- make network connections of its own. The only network traffic is Windows' own language pack download
  (Windows Update/WSUS), and only when the display language is missing;
- send telemetry. Logs and backups stay on the PC in `C:\ProgramData\LanguageProfile`, readable by
  administrators only;
- see or store passwords: admin credentials go into Windows' own UAC prompt;
- change policies or anything outside the language settings listed under "Registry keys touched".

**What security tools may notice, and why:**

| Behaviour | Reason |
|---|---|
| `powershell.exe -ExecutionPolicy Bypass` | Lets the unsigned script run in that process only. The machine policy is unchanged; an enforced `AllSigned` policy still wins. |
| `powershell.exe -EncodedCommand` | Passes a short loader without quoting problems: to the one-time tasks, and to the elevated side when started from a network folder. The loader starts the tool's own script from its job folder (or the hash-verified copy). |
| Temporary scheduled tasks under `\LanguageProfile\` | One runs as SYSTEM to write the lock screen; one per signed-in user runs as that user with standard rights. Each is deleted right after it ran; leftovers of an interrupted run are removed at the next start. |
| `Add-Type` (compiled by the built-in .NET C# compiler) | Declares four Windows API functions (`GetConsoleWindow`, `ShowWindow`, `AllowSetForegroundWindow`, `SetForegroundWindow`) to hide the console window and bring the tool window to the front. |
| `reg.exe load` / `unload` of `NTUSER.DAT` files | Writes accounts that are not signed in (only if ticked) and the new-user template. |
| WMI `GetOwner` on `explorer.exe` processes | Finds out who is signed in. |

**Safeguards:**
- Nothing is changed while anything is BLOCKED.
- Every changed key is backed up first, and Restore writes it back exactly. Removed language packs are
  the exception: they are not restored.
- One run at a time (global mutex).
- The window can't close while another user's profile is loaded.
- `C:\ProgramData\LanguageProfile` is created with SYSTEM/Administrators-only permissions in one step,
  owned by Administrators. On every start the tool checks it. If it is a link, owned by a non-admin, or
  writable by anyone else, it is moved aside unread and a new one is created. Job folders give the
  target user read access only, plus write access to their `out` folder.
- A start from a network folder runs a SHA-256-verified copy from an admin-only folder.

**For a rollout:**
- Have IT security review the script.
- Sign it with the company's code-signing certificate, so it also runs under `AllSigned` and EDR rules
  can trust it by signature.
- Keep it on a read-only share.

## Quick start

1. Double-click `LanguageProfile.cmd` and confirm the UAC prompt. Any administrator account works,
   including one that is not the signed-in user (over-the-shoulder credentials).
2. The **Standard** preset is preselected:
   - display language **en-US**;
   - format **de-CH**;
   - country/region **Switzerland (223)**;
   - keyboard **Swiss German 00000807** on en-US (tip `0409:00000807`).
3. Click **Apply standard setup**. This:
   - resets the targets and options to the default (signed-in user(s), lock screen, new users;
     uninstall the other language packs);
   - runs the readiness check;
   - shows one confirmation with a summary, then applies. The summary names the language packs that
     will be uninstalled.

   If something is BLOCKED, nothing is changed and the readiness list says what to do.
4. The result tells you who must sign out and whether a restart is needed. When a restart is needed,
   an orange "RESTART REQUIRED" dialog shows the reasons:
   - **Restart later** is the default button: Enter, Esc and closing the dialog choose it;
   - **Restart now** has to be clicked, and closes open programs without saving.

   After "later", an orange bar stays at the top of the window with a **Restart now...** button that
   asks again, with No as the default.

Step by step instead of one click: the bar below the preset shows where you are, with a one-line hint
for the next step:

**1 Choose settings** > **2 Preview changes** > **3 Apply** > **4 Sign out / restart**

- On the Configure tab, the blue **Next: Preview changes** button is always visible at the bottom right,
  next to the readiness summary.
- The preview has a **Back to settings** button and the blue **Apply these changes** button.
- The steps can be clicked to jump between the tabs. Nothing is changed before the confirmation.

**Uninstall other language packs** is on by default. The orange box under Options lists the packs that
will be removed on this PC (for example "English (United Kingdom) [en-GB]"). It is also a WARNING item in
the readiness list and in the confirmation. Untick it to keep the packs; Apply removes the other languages
from the language lists of the selected accounts either way.

Tabs:
- **Configure**: preset, fields, targets, options and the live readiness panel.
- **Status**: read-only state of every profile, including hidden layouts, re-add risks and policies.
- **Preview and apply**: exactly what will be installed, set and removed, per target, plus the live log.
- **Restore**: lists the backups.

### Starting from a network folder
Double-click `LanguageProfile.cmd` in the network folder (mapped drive or `\\server\share`) and enter
the admin credentials. Don't use "Run as administrator" on a mapped drive: the admin account can't see
the drive mappings of the signed-in user.

The elevated admin account usually can't see the user's mapped drives or read the share. So the tool
handles it like this:
1. Before the UAC prompt, the tool copies itself into the user's temp folder (`%TEMP%\LanguageProfile-Launch`),
   as the user, and records the SHA-256 of every file.
2. After the UAC prompt, the elevated part copies those files into a new folder under
   `C:\Windows\Temp` that only SYSTEM and Administrators can write to. It checks every file against the
   recorded hash, then starts that copy. A file changed in between stops the start with a message.
3. Both copies are deleted afterwards.

The session log names the network folder it was started from.

While the elevated part starts, the launcher window shows "Starting Language Profile..." until the
tool window is visible. If the elevated part stops before that, the launcher shows its exit code.
The session log records how long the window, the lists and the first scan took.

## Command line (Intune / SCCM / SYSTEM)

```
LanguageProfile.cmd -Preset Standard
LanguageProfile.cmd -Preset Standard -Target AllUsers,LockScreen,NewUsers
LanguageProfile.cmd -Preset Standard -Preview            (readiness + preview, no change)
LanguageProfile.cmd -Preset Standard -Verify             (detection rule: 0 = compliant, 5 = not)
LanguageProfile.cmd -Status [-Json]                      (read-only state of every profile)
LanguageProfile.cmd -Restore Latest                      (or a backup folder path)
LanguageProfile.cmd -DisplayLanguage en-US -RegionalFormat de-CH -GeoId 223 -Keyboard 00000807,00000409
```

| Parameter | Meaning |
|---|---|
| `-Preset <name>` | A preset from `presets.json`. Explicit fields override it. |
| `-DisplayLanguage`, `-RegionalFormat`, `-GeoId`, `-Keyboard` | The profile. The first keyboard is the default. GeoId defaults to the region of the format. |
| `-Target` | Default `SignedIn,LockScreen,NewUsers`. Other values: `AllUsers`, a SID, or an account name. |
| `-KeepLanguageSync` | Do not disable language sync (default: disabled). |
| `-AllowRemoteKeyboardLayout` | Do not set `IgnoreRemoteKeyboardLayout=1` (default: set). |
| `-SetSystemLocale [-SystemLocale xx-XX]` | Also set the system locale for non-Unicode programs. Restart needed. |
| `-KeepOtherLanguages` | Do not uninstall the other display language packs. By default they are uninstalled, the same as in the GUI. The display language being applied is never removed, and the languages are removed from the language lists either way. |
| `-UninstallOtherLanguages` | Uninstall the other language packs even if the preset has `"uninstallOtherLanguages": false`. |
| `-LanguageSource <folder>` | Folder with `Microsoft-Windows-Client-Language-Pack_x64_<tag>.cab` from the Languages and Optional Features ISO. When given, the pack is installed from there (DISM) instead of Windows Update/WSUS. |
| `-ApplyReadyParts` | If something is blocked, apply only the parts that are ready (exit code 4). |
| `-TaskTimeoutMinutes` | How long to wait for the per-user task (default 10). |

**Exit codes**

| Code | Meaning |
|---|---|
| 0 | Done |
| 3010 | Done, restart needed (Intune/SCCM: soft reboot) |
| 2 | Blocked by a missing prerequisite. Nothing was changed. |
| 4 | Partially applied, only with `-ApplyReadyParts`. The output lists what was skipped. |
| 5 | `-Verify`: the PC does not match the profile |
| 1 | Error. The log says how far it got; Restore can undo it. |

**Intune Win32 app:**
- Install command: `LanguageProfile.cmd -Preset Standard -Target AllUsers,LockScreen,NewUsers`
- Detection: a custom script that runs `LanguageProfile.ps1 -Preset Standard -Verify -Target ...`
  and reports success on exit code 0.
- Running as SYSTEM is supported: the targets are always resolved by SID.

## presets.json

```json
{ "presets": [
    { "name": "Standard", "description": "...", "displayLanguage": "en-US", "regionalFormat": "de-CH",
      "geoId": 223, "keyboards": [ "00000807" ] }
] }
```

- Required fields: `name`, `displayLanguage`, `regionalFormat`, `keyboards` (8-hex-digit layout IDs).
- Optional fields:
  - `geoId` (default: the region of the format);
  - `description`;
  - `systemLocale` (used when "set system locale" is on; default: the format);
  - `uninstallOtherLanguages` (`true` or `false`, default `true`): the preselected state of
    "Uninstall other language packs" in the GUI, and the CLI default for this preset.
- Invalid presets are skipped with a warning.
- If `Standard` is missing or the file is unreadable, a built-in Standard preset is used, so the
  one-click path always works.

## How it works

### Architecture
- `LanguageProfile.ps1` has four parts:
  - the **engine**: a dynamic module with no UI code;
  - the **worker**: a small script that runs *inside a target account*;
  - the **WPF front-end**;
  - the **CLI**.
- The GUI runs every slow operation in a background runspace that loads the same engine. These are
  the scan, the language-pack install, apply and restore. The UI stays responsive and the log streams live.
- The engine never uses HKCU or `%USERPROFILE%` of the elevated process. Every target is addressed
  by SID. The only code that touches HKCU is the worker, and it refuses to run if its SID is not
  the target's SID.

### How each target is written
| Target | How |
|---|---|
| Signed-in user (owns an `explorer.exe`) | A one-time scheduled task runs the worker as that user (interactive, limited, only when logged on). The tool waits, collects the result and the worker log, then deletes the task and its job folder. **Fallback:** if PowerShell cannot run the worker in that session, the verified reference is written directly into the user's loaded hive. This happens with security software, AppLocker / App Control (Constrained Language Mode) or a timeout. The settings are then active after sign-out and sign-in, and the result shows a warning with the reason. |
| User whose profile is loaded without a desktop (e.g. the over-the-shoulder admin) | Written directly into `HKU\<SID>`. |
| User who is not signed in | `NTUSER.DAT` is loaded under `HKU\LanguageProfile_<SID>`, written, then unloaded in `finally` (after `[gc]::Collect()`). Locked or damaged profiles are skipped with a warning. |
| Lock/welcome screen | The worker runs **as SYSTEM**. The SYSTEM account's hive is `HKU\.DEFAULT`, which is the lock screen. Also `Set-SystemPreferredUILanguage` where it exists. |
| System accounts | `HKU\S-1-5-19` and `HKU\S-1-5-20` get an exact copy of `.DEFAULT`'s language keys. |
| New users | The Default profile hive (path from the `Default` value in ProfileList) gets the same exact copy. |

The **recipe** that runs inside an account:
0. `Set-WinCultureFromLanguageListOptOut -OptOut $true`, plus `User Profile\UserLocaleFromLanguageProfileOptOut = 1`
   (the value the tool verifies). Without it, Windows sets the regional format to the display language's
   whenever the language list or the display language changes. Settings then shows "Use Windows display
   language", and the format turns into en-US instead of de-CH: right away, or a few minutes after the next
   sign-in. The step runs before the list changes. After `Set-Culture` it runs again, and the format is set
   once more if it was switched back in between.
1. `New-WinUserLanguageList <display>`, clear its tips, add `LLLL:KKKKKKKK` for each keyboard.
   LLLL = `'{0:X4}' -f` the display LCID. Display languages with LCID 4096 are rejected.
2. `Set-WinUserLanguageList -Force`
3. `Set-WinDefaultInputMethodOverride <first tip>`
4. `Set-WinUILanguageOverride`
5. `Set-Culture`
6. `Set-WinHomeLocation`
7. Rewrite `Keyboard Layout\Preload` so that only entries resolving (through `Substitutes`) to the
   chosen tips remain, in the chosen order, renumbered 1..n. Unreferenced `Substitutes` are dropped.

   On Windows 11 25H2, Windows itself writes Swiss German on en-US as `Preload 1 = 00000409` with
   `Substitutes 00000409 = 00000807`. Older builds use `d0010409 -> 00000807`. Both are understood,
   and the tool keeps whatever Windows wrote.
8. Make `User Profile System Backup` an exact copy of `User Profile`. `Set-WinUserLanguageList` does
   not update the backup, and Windows can restore the language list from it.
9. Remove text-input (CTF) entries for every language except the display language. Windows leaves
   them behind in `CTF\SortOrder\AssemblyItem` and `CTF\Assemblies`.
10. Optionally, language sync off.

If `Set-WinUILanguageOverride` fails right after a language pack was installed (because the pack is
active only after a restart), `PreferredUILanguages` is written directly and a warning is logged.

### Lock screen and new users: decision (b), refined
I chose option **(b)**: write `HKU\.DEFAULT` and the Default profile hive directly. I did **not**
copy from the elevated account (option a). Reasons:

1. **Option (a) changes an account that is not a target.** With over-the-shoulder elevation, the
   copy source is the admin's real profile. If that admin uses settings sync (Microsoft account or
   Enterprise State Roaming), the temporary language list can sync to the admin's other devices
   before it is restored. A crash between apply and restore would also leave the admin changed.
2. **The same path works everywhere.** In unattended mode the running account *is* SYSTEM, whose
   hive is `.DEFAULT`, so (a) would behave differently for GUI and CLI. (b) is identical for both,
   and for Windows 10 and 11. It also avoids `control.exe intl.cpl`, which hands the work to
   `rundll32` and returns early.
3. **The tool needs a hive writer anyway**, for users who are not signed in and for the mandatory
   exact mirror of `Preload` and `Substitutes`. With (b), `.DEFAULT` and Default are two more
   targets of the same writer, with real replace behaviour. With (a) the tool would run a copy that
   is known to leave layouts behind and then patch it.

**The refinement.** I did not hand-compute the ~40 values that `Set-Culture` writes (formats, the
User Profile tree, `CachedLanguageName`, and so on). Instead, the official cmdlets run *as SYSTEM*,
so Windows itself writes the exact values into `.DEFAULT`, which is a target anyway. That state is
then verified and copied with replace semantics into:
- `S-1-5-19` and `S-1-5-20`;
- the Default profile;
- users who are not signed in.

If the lock screen is not selected but such a copy is needed, `.DEFAULT` is used as a temporary
reference and restored right afterwards. The readiness panel says so.

The key assumption to confirm in the VM is that the International cmdlets work when run as SYSTEM
from a scheduled task. `tools/Capture-RegistryDiff.ps1 -Scenario RecipeAsSystem` tests exactly that.

### `Install-Language -CopyToSettings`: not used
That switch also copies the language to the device's system locale, input method, speech settings
and system preferred UI language. "Input method" means the language's default keyboard: US for
en-US, which is exactly the classic "US keyboard comes back" symptom. It would also change the
system locale, which is a separate option that is off by default.

So the tool installs with `Install-Language <tag> -ExcludeFeatures` (no basic typing, OCR or speech)
and sets the system UI language, the lock screen and new users explicitly.

The install runs as a background job, with progress and a Cancel button. Cancel stops the wait and
changes nothing else; Windows may still finish the download in the background.

### Display languages offered
- The list is embedded in the script (`$script:DisplayLanguageTable`):
  - the 38 full language packs (Install-Language can install them);
  - about 70 Local Experience Pack (LIP/LXP) languages, each with its required base language;
  - ca-ES, eu-ES, gl-ES, id-ID and vi-VN, which also ship as CABs on Windows 11.
- The table was transcribed from Microsoft's "Available languages for Windows" page, which could
  not be fetched while building the tool. **Please compare it with the page once.**
- "Installed" is the union of:
  - `Win32_OperatingSystem.MUILanguages`;
  - `HKLM\SYSTEM\CurrentControlSet\Control\MUI\UILanguages`;
  - `Get-InstalledLanguage` entries whose `LanguagePacks` is not `None` (if the cmdlet exists);
  - the current UI culture.
- "Full pack" (usable for the welcome screen) means MUILanguages, MUI\UILanguages, or `LpCab` in
  Get-InstalledLanguage. Everything else that is installed counts as LXP only.

## Readiness check
Every item shows **OK**, **AUTOMATIC** (will be added automatically), **WARNING**, **INFO** or
**BLOCKED** with steps. The check is re-evaluated live as choices change.

| Item | Behaviour |
|---|---|
| Admin rights / PowerShell language mode | Must be elevated and in FullLanguage mode. |
| Windows version | Lists capabilities (Install-Language, Set-SystemPreferredUILanguage). Warns on untested builds. |
| Display language pack | **Installed:** OK. **Missing and installable:** AUTOMATIC. **Single-language edition, or LXP-only language:** BLOCKED, with steps for the user (Settings > Time & language > Language & region > Add a language) and for IT (`DISM /Online /Add-Package` with the CAB from the Languages and Optional Features ISO, or `-LanguageSource`). |
| WSUS without a repair source | Warns that the download may fail with **0x800f0954** and names the GPO "Specify settings for optional component installation and component repair" (Computer Configuration > Administrative Templates > System). A real 0x800f0954 during install is shown with this explanation, not as a raw error. |
| Lock-screen suitability | **Full pack:** OK. **LXP only:** on Windows 10 the full pack is added automatically when possible, otherwise BLOCKED for the lock screen. On Windows 11 it is only a warning. |
| Keyboards | The layout ID must exist under `Keyboard Layouts` and its DLL must be present. Otherwise BLOCKED: "install the custom layout first". Also notes that the taskbar shows "ENG" while typing Swiss German. |
| Regional format / GeoId | Must be a specific culture (a built-in format needs no download). |
| Pending restart | Windows waits for a restart (Component Based Servicing `RebootPending` / `PackagesPending`, or Windows Update `RebootRequired`). Installing or removing a language pack on top of that is unreliable, so only that is held back: **BLOCKED** if the display language pack must be installed (the accounts cascade, because they need it). Otherwise it is a **WARNING**: the language settings are applied normally, and other language packs are not removed in this run. The readiness item, the preview, the confirmation and the result say so, and a run after the restart removes them. With "uninstall other packs" on and no other pack installed, nothing is held back at all. |
| GPO/Intune policies | Read from `Software\Policies\Microsoft\Control Panel\International` (HKLM and every target), `...\Control Panel\Desktop` (PreferredUILanguages, MultiUILanguageID), `HKLM\SOFTWARE\Policies\Microsoft\MUI\Settings` and Intune's `PolicyManager\current\device\TimeLanguageSettings`. Policies that would override the result are BLOCKED, with the policy path, the GPMC setting name, and who must change it (gpresult / Intune profiles). The tool never changes policies. |
| Targets | Each target shows how it will be written. Task Scheduler must run for signed-in users. |
| Options | Sync, RDP, system locale (restart and legacy-app warning). |
| Uninstall other language packs (on by default) | WARNING that names the packs to be removed and the non-selected users who would lose their display language. Without `Uninstall-Language` (older Windows 10) it is a WARNING too: the packs stay installed, everything else is applied. |
| Optional features | INFO: not required, not installed, not an error. |

If anything is BLOCKED, Apply changes **nothing**. "Apply only the parts that are ready"
(`-ApplyReadyParts`) is a separate, explicitly labelled choice, and it reports exactly what was skipped.

## Why layouts come back, and what the tool does about each cause
| # | Cause | Handling |
|---|---|---|
| 1 | The display language is missing from the language list, so Windows re-adds it **with its default keyboard**. | The list is exactly one entry: the display language with the chosen keyboards attached. Status shows this risk. |
| 2 | Lock-screen layouts are pulled into the session at sign-in. | `.DEFAULT` gets the identical recipe and Preload. Status shows lock-screen layouts a user doesn't have. |
| 3 | RDP/Citrix injects the client's layout. | `HKLM\SYSTEM\CurrentControlSet\Control\Keyboard Layout\IgnoreRemoteKeyboardLayout = 1` (option, on by default). |
| 4 | Settings sync restores old lists. | `...\SettingSync\Groups\Language\Enabled = 0` per target (option, on by default). |
| 5 | Hidden Preload entries. | Preload/Substitutes are rewritten in every target. Status lists hidden entries (Preload entries mapped through Substitutes that are not in the list). |
| 5a | Windows' backup of the language list (`User Profile System Backup`) keeps old keyboards. The registry diff showed the US keyboard still there after `Set-WinUserLanguageList`, and Windows can restore the list from that backup. | The backup is rewritten to equal the new list in every target. Status and `-Verify` report a stale backup. |
| 5b | Text-input entries of removed languages (`CTF\SortOrder`, `CTF\Assemblies`). The diff showed en-GB with a German keyboard left behind, and Microsoft's own "copy to welcome screen" spread it to the lock screen. | Removed in every target. Status and `-Verify` report leftovers. |
| 5c | The regional format follows the display language. This is Windows' default: the format is switched to the display language's (en-US) whenever the list or the display language changes. Settings shows "Use Windows display language". Seen on Windows 11 25H2: de-CH was set, then turned back into en-US within seconds, and again a few minutes after the restart. | `Set-WinCultureFromLanguageListOptOut -OptOut $true` / `UserLocaleFromLanguageProfileOptOut = 1` in every target, before the list changes. Status, the preview and `-Verify` report it. |
| 6 | GPO/Intune policies. | Detected, reported and BLOCKED, never fought. |
| 7 | PowerShell traps. | All registry writes use the .NET API, never `New-Item -Force`. `reg.exe` and `icacls.exe` run through a wrapper with a local `$ErrorActionPreference='Continue'` that checks `$LASTEXITCODE`. |
| 8 | Hive handling. | `[gc]::Collect()` and `WaitForPendingFinalizers()` before unloading, unload in `finally` with retries. Loaded hives are used in place. Stale mounts from a crashed run are unloaded at start. The GUI cannot be closed while a hive may be loaded. |

## Registry keys touched
Before any change, every key below is exported **per target** to `%ProgramData%\LanguageProfile\Backups\<timestamp>_apply\`:
- as `.reg` files, for humans;
- as `manifest.json` snapshots, which Restore uses for an exact delete-and-rewrite. Plain `reg import` would only merge.

**In each user-type hive** (selected users, `HKU\.DEFAULT`, `S-1-5-19`, `S-1-5-20`, Default profile), relative to the hive root:

| Key | What | How it is written |
|---|---|---|
| `Control Panel\International` | All values (`Locale`, `LocaleName`, `sShortDate`, ...) | Values replaced. Subkeys such as `Calendars` untouched. |
| `Control Panel\International\User Profile` | `Languages`, `InputMethodOverride`, `UserLocaleFromLanguageProfileOptOut = 1` (keep the regional format), per-language subkey with tips | Whole key replaced |
| `Control Panel\International\User Profile System Backup` | Same layout | Whole key replaced |
| `Control Panel\International\Geo` | `Nation`, `Name` | Whole key replaced |
| `Control Panel\Desktop` | **Only** `PreferredUILanguages`, `PreferredUILanguagesPending`, `PreviousPreferredUILanguages` | Listed values replaced. Wallpaper and other values are untouched. |
| `Control Panel\Desktop\MuiCached` | `MachinePreferredUILanguages` | Whole key replaced |
| `Keyboard Layout\Preload` | `1..n` | Deleted, recreated, values written |
| `Keyboard Layout\Substitutes` | `<Preload value> -> layout` | Deleted, recreated, values written |
| `Software\Microsoft\CTF\SortOrder` | Text-input order per language (`AssemblyItem\0x<langid>`, `Language`) | Other languages removed (signed-in users, .DEFAULT); whole key replaced (copies) |
| `Software\Microsoft\CTF\Assemblies` | Default input profile per language | Same as above |
| `Software\Microsoft\Windows\CurrentVersion\SettingSync\Groups\Language` | `Enabled = 0` | Value set (option; not in .DEFAULT, S-1-5-19 or S-1-5-20) |
| `Software\LanguageProfile\Jobs\<id>` | Temporary report of the in-session step (`Started`, `Log`, `Result`) | Created by the step in the account's own hive, read by the tool, deleted right afterwards |

In signed-in users and in `.DEFAULT`, these keys are written by the Windows cmdlets themselves, plus
the Preload rewrite, the backup sync and the CTF cleanup. In all other hives they are an exact copy
of `.DEFAULT` after the recipe. If a key did not exist before, Restore removes it again.

**Machine:**

| Item | When |
|---|---|
| `HKLM\SYSTEM\CurrentControlSet\Control\Keyboard Layout\IgnoreRemoteKeyboardLayout = 1` (DWORD) | RDP option (default on) |
| System preferred UI language (`Set-SystemPreferredUILanguage`) | Lock screen selected, cmdlet available |
| System locale (`Set-WinSystemLocale`) | Option, default off |
| Language packs (`Install-Language`, `Add-WindowsPackage`, `Uninstall-Language`) | When needed / option. **Not rolled back by Restore.** |
| Scheduled tasks under `\LanguageProfile\` | One-time worker tasks, deleted after each run |
| `%ProgramData%\LanguageProfile\{Logs,Backups,Jobs}` | Restricted to SYSTEM and Administrators. Each job folder also gives the target user read access, and write access to its `out\` subfolder only. |

**Why `%ProgramData%\LanguageProfile` asks normal users for admin rights:**
- It holds the backups (every account's language settings) and the scripts the tool runs **as SYSTEM**.
- If normal users could write there, any user could replace such a script and run code as SYSTEM. That's also why the tool doesn't use `C:\temp` or a user's AppData for this.
- The step that runs in a user's session (not elevated, on purpose) only needs to read its script. It reports back through the user's own registry (`Software\LanguageProfile\Jobs\<id>`), which a user can always write to; `out\` is only a second channel.
- Job folders are deleted without following junctions, so a user cannot redirect the elevated cleanup.

**Read only:**
- `ProfileList`;
- `Keyboard Layouts`;
- policy keys;
- Windows Update / servicing policies (WSUS detection);
- reboot-pending keys;
- `MUI\UILanguages`.

The Status tab and the scan briefly load the `NTUSER.DAT` of profiles that are not signed in
(`reg load` / `reg unload`) to read them. They write nothing.

### Registry diff results (Windows 11 Enterprise 25H2, build 26200)
Captured with `tools/Capture-RegistryDiff.ps1` on a real company device:
- the recipe was run in the signed-in user;
- the recipe was run as SYSTEM (lock screen);
- Microsoft's `Copy-UserInternationalSettingsToSystem` was run from a different admin account.

The language-related part of the data is kept in `tests/fixtures/win11-25h2-registry.json`. The
engine tests run the tool's logic against it.

| What Windows wrote | Consequence for the tool |
|---|---|
| `Control Panel\International` values, `User Profile` (incl. new values `WindowsOverride` = display language, `InputMethodOverride`), `Geo`, `Keyboard Layout\Preload`/`Substitutes` | Already in the key set. The display language is now read from `WindowsOverride` first. |
| `Control Panel\Desktop\PreferredUILanguagesPending` (not `PreferredUILanguages`) | Already in the key set; becomes active at the next sign-in. |
| `Software\Microsoft\CTF\SortOrder` and `CTF\Assemblies` (recipe and Microsoft's copy) | **Added** to the key set, plus cleanup of other languages. |
| `User Profile System Backup`: **not updated**, still the old list with the US keyboard | **New step:** the backup is rewritten. |
| Caches that Windows rebuilds itself: `Software\Classes\Local Settings\MuiCache`, `Spelling\Spellers`, `TabletTip\1.7`, `CloudStore` (settings sync cache), `Internet Explorer\International\AcceptLanguage` | Not copied to profiles that are not signed in. Windows creates or updates them when the account next changes its language list. |
| `Set-SystemPreferredUILanguage` (already en-US) | No change. |
| Microsoft's copy wrote only `.DEFAULT`, and only from the *running* account: here the admin's old list (en-CH plus the US keyboard) | Confirms decision (b). Copying from the elevated account would have put the admin's leftovers on the lock screen. |

The diff tool is still available for other Windows builds. Double-click `tools/Capture-RegistryDiff.cmd`;
the results go to `C:\Users\Public\Documents\LanguageProfile-Diff`.

## Backups, Restore, logs
- Backups go to `%ProgramData%\LanguageProfile\Backups\<timestamp>_apply\`: `manifest.json` plus one `.reg` file per key and target.
- **Restore** is available in the Restore tab or with `-Restore Latest|<folder>`:
  - it first backs up the current state;
  - it then writes every key back exactly, per target. It finds the hive again by SID, loading it if needed.
  - Signed-in users must sign out afterwards; restart for the lock screen.
  - **Installed or removed language packs are not rolled back.**
- Logs: `%ProgramData%\LanguageProfile\Logs\LanguageProfile_<time>_<Session|Apply|Restore|Status|...>_<pid>.log`.
  Every run writes one, including the worker logs from inside each account.
- Every operation is idempotent: running the same profile again produces the same state.
- Only one instance can make changes at a time (global mutex).

## Known limitations
- Text-services input methods (Japanese, Chinese and Korean IMEs) are not offered. The keyboard list contains classic layouts (KLIDs) only.
- A short console flash may appear in a signed-in user's session while the one-time task runs.
- On managed devices, PowerShell may be blocked or restricted for standard users. In that case the in-session step can't run, and the fallback writes the user's profile directly. The new settings show up only after sign-out and sign-in, not immediately. The log names the reason:
  - "did not start / was stopped": security software, or a policy that blocks PowerShell;
  - "ConstrainedLanguage": AppLocker / App Control;
  - "antivirus / AMSI".
- While an offline profile's hive is loaded, which takes a few seconds, that user cannot sign in.
- On Windows 10 it is not documented whether the `LanguagePackManagement` module (`Install-Language`) is present. The tool checks at runtime and shows the manual steps if it is not.
- If an execution policy is enforced by GPO (`AllSigned`), `LanguageProfile.ps1` itself won't start: sign it. The per-user worker is unaffected (it is loaded as a script block).
- The lock-screen path runs the International cmdlets as SYSTEM through a scheduled task. This was confirmed on Windows 11 25H2; Windows 10 22H2 is not tested yet.

## Development
```
pwsh -File tests/Lint-PS51.ps1        # parse, PS 5.1 compatibility, ASCII-only, XAML names
pwsh -File tests/Engine.Tests.ps1     # 133 engine tests; registry logic runs against a fake registry
                                      # loaded with real Windows 11 25H2 data (tests/fixtures)
```
