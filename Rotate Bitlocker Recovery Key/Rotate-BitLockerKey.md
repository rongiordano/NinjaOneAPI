# Rotate-BitLockerKey.ps1

Rotates the BitLocker recovery password on every protected volume of a Windows endpoint, backs the new key up to Entra ID (Azure AD) and/or on-prem Active Directory, and can optionally record the new Recovery Key ID in a NinjaOne custom field.

## Overview

| Item | Detail |
|---|---|
| **Script** | `Rotate-BitLockerKey.ps1` |
| **Language** | PowerShell (5.1+) |
| **Run as** | SYSTEM (e.g. via a NinjaOne automation policy or scripted task) |
| **Supported OS** | Windows 10/11, Windows Server 2016+ |
| **Prerequisites** | BitLocker enabled on at least one volume; BitLocker PowerShell module available |
| **Exit codes** | `0` = completed or nothing to do; `1` = BitLocker module not available |

## What It Does

1. Verifies the `Get-BitLockerVolume` cmdlet exists. Exits with code `1` if not.
2. Enumerates volumes where `ProtectionStatus` is `On` **or** `VolumeStatus` is `FullyEncrypted`. Exits `0` with a warning if none are found.
3. For each volume:
   1. Finds existing `RecoveryPassword` key protectors. If none exist, adds one first.
   2. Removes every existing recovery password protector.
   3. Adds a new recovery password protector.
   4. Re-reads the volume and selects the new protector.
   5. Logs the new Recovery Key ID and Recovery Password.
   6. Backs up the new key to Entra ID and/or AD (per configuration).
   7. Optionally writes the Key ID to a NinjaOne custom field.
4. Logs a completion message.

Errors on one drive are caught and logged; processing continues with the next drive.

## Configuration

Edit the variables at the top of the script.

| Variable | Default | Description |
|---|---|---|
| `$BackupToAzureAD` | `$true` | Back up the new key to Entra ID using `BackupToAAD-BitLockerKeyProtector`. Requires an Entra-joined or hybrid-joined device. |
| `$BackupToAD` | `$false` | Back up the new key to on-prem AD using `Backup-BitLockerKeyProtector`. Requires a domain-joined device and the AD schema/GPO configured to store recovery info. |
| `$WriteToNinja` | `$false` | Write the new Recovery Key ID to a NinjaOne custom field using `Ninja-Property-Set`. |
| `$NinjaFieldName` | `bitlockerKeyId` | Name of the NinjaOne device custom field to write. Must exist and be writable by scripts. |

## NinjaOne Setup

To use the custom field option:

1. Create a device custom field (type **Text**) named `bitlockerKeyId`, or change `$NinjaFieldName` to match your field.
2. Set the field's **Automation** permission to *Write* (or Read/Write).
3. Set `$WriteToNinja = $true`.
4. Deploy the script as an automation running as **System** on Windows devices.

Note: `Ninja-Property-Set` is only available when the script runs inside the NinjaOne agent. It will fail if run manually in a standard PowerShell session.

Only the Key ID (a GUID) is written to the custom field, never the recovery password itself.

## Logging

The `Write-Log` helper writes timestamped, color-coded lines to the console:

```
[2026-12-03 12:43:10] [INFO] Found 2 BitLocker-protected volume(s).
```

Levels: `INFO` (cyan), `SUCCESS` (green), `WARN` (yellow), `ERROR` (red). In NinjaOne, this output appears in the script result/activity details.

## Behavior Notes and Caveats

- **Recovery password is logged in plain text.** The script prints the new recovery password via `Write-Log`. In NinjaOne this output is stored in activity/script results and is visible to anyone with access. Remove or comment out that log line if your policy does not allow it.
- **Old key is removed before the new one is created.** If adding the new protector fails after the old one is removed, the drive is left without a recovery password. The `catch` block logs the error but does not restore the old key. Consider reversing the order (add new, verify, then remove old) for safer operation.
- **Redundant add when no protector exists.** If no recovery password protector is found, the script adds one, then immediately removes it in the removal loop and adds another. This is harmless but unnecessary.
- **Backup failures are non-fatal.** Entra ID or AD backup errors are logged as warnings and the script still reports success for the rotation. Check the log to confirm the key escrow actually succeeded; otherwise the new key may exist only on the device.
- **Only recovery passwords are rotated.** TPM, PIN, password, and startup key protectors are untouched.
- **Select-Object -First 1.** If a volume has more than one recovery password protector after rotation, only the first is backed up and reported.
- **`$ErrorActionPreference = "Stop"`** makes non-terminating errors terminating, which is what lets the `try/catch` blocks work.

## Usage

Run locally (elevated, or as SYSTEM) for testing:

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\Rotate-BitLockerKey.ps1
```

In NinjaOne: **Administration → Library → Automation → Add automation**, language PowerShell, OS Windows, run as **System**, then paste the script. Run it as a scheduled task or on demand.

## Troubleshooting

| Symptom | Likely cause / fix |
|---|---|
| `BitLocker module not available on this system.` | BitLocker feature not installed (common on Server) or unsupported edition. Install the BitLocker feature or run on a supported SKU. |
| `No BitLocker-protected volumes found.` | Drive not encrypted or protection suspended. Script exits `0`. |
| `Azure AD backup failed` | Device is not Entra-joined/hybrid-joined, or has no connectivity to Entra ID. |
| `Active Directory backup failed` | Device is not domain-joined, no DC reachable, or the domain is not configured to store BitLocker recovery info. |
| `Failed to write to NinjaOne custom field` | Field does not exist, wrong name, automation permission not enabled, or script run outside the NinjaOne agent. |
| `Failed to retrieve new key protector` | The new protector was not created. Check the BitLocker event log (Microsoft-Windows-BitLocker-API) and verify the volume state. |

## Security Considerations

- Treat script output as sensitive because it contains recovery passwords.
- Restrict who can view NinjaOne activity logs and automation results.
- Confirm that escrow to Entra ID/AD succeeded before relying on the new key.
- Test on a non-production device first, and make sure you can retrieve the key from Entra ID/AD before rolling out broadly.
