# Hide Windows Update Page (Registry)

**Script:** `hide_windows_update_registry.ps1`

## Purpose

Hides the **Windows Update** page in the Windows Settings app by setting the `SettingsPageVisibility` registry value. Users can no longer open that page from Settings.

This does **not** stop Windows Update from running. Updates are still detected, downloaded, and installed according to whatever update policy is in place. It only removes the page from the UI.

## What it changes

| Item | Value |
|------|-------|
| Key | `HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer` |
| Value name | `SettingsPageVisibility` |
| Type | `REG_SZ` (String) |
| Data | `hide:windowsupdate` |

Applies to the whole machine (all users). Windows reads this value when Settings opens, so a reboot is not normally required. An already-open Settings window may need to be closed and reopened.

## Requirements

- Windows 10 / 11
- Administrator or SYSTEM rights (it writes to `HKLM`)
- 64-bit PowerShell. A 32-bit host on a 64-bit OS would be redirected to `WOW6432Node`, so the script stops with an error in that case.
- No network access, API keys, tokens, or external modules. The script touches only the local registry and is not tied to any specific environment or RMM.

## How it works

The script defines a reusable helper, `Registry.ShouldBe`, which makes a registry value match a desired state:

1. Creates the registry key if it does not exist.
2. Confirms the path is a registry path.
3. Creates the value if it is missing.
4. Recreates the value with the correct type if the type is wrong.
5. Corrects the data if it is wrong.
6. Re-checks and repeats up to 3 times. If the value still does not match, it throws an error.

The main section then checks for elevation and a 64-bit process, calls the helper for `SettingsPageVisibility`, and exits.

The helper accepts any of `String`, `ExpandString`, `Binary`, `DWord`, `MultiString`, and `QWord`, and compares array values (Binary, MultiString) correctly, so it can be reused for other registry settings.

## Usage

### Run manually

From an elevated 64-bit PowerShell prompt:

```powershell
.\hide_windows_update_registry.ps1
```

### Run from an RMM (for example NinjaOne)

1. Create a new PowerShell script in your automation library and paste in the script.
2. Set the run-as context to **System** and the OS to **Windows**.
3. Run it on a device or schedule it against a policy or group.

No parameters or script variables are needed.

### Exit codes

| Code | Meaning |
|------|---------|
| `0` | Success. The value is set as intended. |
| `1` | Failure. The error message explains why (not elevated, 32-bit host, or the value could not be set). |

## Verify

```powershell
Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer' -Name SettingsPageVisibility
```

Expected output includes `SettingsPageVisibility : hide:windowsupdate`. You can also open **Settings** and confirm the Windows Update page is gone.

## Undo

Remove the value to restore the page:

```powershell
Remove-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\Explorer' -Name 'SettingsPageVisibility'
```

## Known limitations

- **Overwrites existing values.** If `SettingsPageVisibility` already holds something else (for example a `showonly:` list or other `hide:` entries separated by semicolons), the script replaces it. Check for existing values before deploying to machines that may already use this setting. Multiple pages are hidden by combining them in one value, for example `hide:windowsupdate;windowsdefender`.
- **UI only.** Users can still reach update functions through other routes (command line, other tools, or a direct `ms-settings:windowsupdate` link may be blocked, but update services keep running).
- **Group Policy may override.** If a GPO sets the same key, Group Policy will overwrite this value at its next refresh.

## Changes from the original script

| # | Issue | Fix |
|---|-------|-----|
| 1 | The "is this a registry path" check could never trigger. The `!` applied to the provider name before `-eq`, and the conditions were joined with `-and`. | Replaced with `(Get-Item $Path).PSProvider.Name -ne 'Registry'`. |
| 2 | The type correction ran `Set-ItemProperty` without a type, so a wrong type was never changed. | Uses `New-ItemProperty -PropertyType $Type -Force` to recreate the value with the right type. |
| 3 | `-ne` comparison would misbehave on array values (Binary, MultiString). | Added `Test-ValueMatch`, which compares arrays by joining their elements. |
| 4 | The function could fail silently after 3 attempts. | Throws an error if the value still does not match. |
| 5 | No elevation or bitness checks, and no exit codes for an RMM to report on. | Added admin and 64-bit checks, try/catch, and exit codes `0` / `1`. |
| 6 | The file name mentioned GPO, but the script writes the registry directly. | Renamed to `hide_windows_update_registry.ps1`. |
