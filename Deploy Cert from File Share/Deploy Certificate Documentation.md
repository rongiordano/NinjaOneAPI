# Deploy Certificate from File Share

A PowerShell script that copies a PFX certificate from a network file share and imports it into a Windows certificate store. It is not tied to any specific environment, product or API, and it runs on any Windows machine. It also works well as a NinjaOne (or other RMM) automation script.

## What it does

1. Reads its settings from parameters, or from environment variables (NinjaOne Script Variables) if parameters are not given.
2. Validates the input and the target store path.
3. Confirms the PFX exists on the file share.
4. Copies the PFX to a unique temporary folder under `%TEMP%`.
5. Reads the certificate thumbprint from the PFX and checks whether it is already in the target store.
6. Imports the certificate if it is not already installed.
7. Deletes the temporary copy, whether the run succeeded or failed.
8. Exits with `0` on success (including "already installed") or `1` on any failure.

## Requirements

- Windows PowerShell 5.1 or PowerShell 7 on Windows (uses the `Get-PfxData` and `Import-PfxCertificate` cmdlets from the PKI module).
- Run elevated (as administrator or SYSTEM) when importing to `Cert:\LocalMachine\...`.
- Network access to the file share, with read permission on the PFX for the account running the script.

## Parameters

| Parameter | Environment variable | Required | Default | Description |
|---|---|---|---|---|
| `-FileShare` | `fileShare` | Yes | none | UNC path to the folder holding the PFX, e.g. `\\fs01\certificates` |
| `-CertFileName` | `certFileName` | Yes | none | File name of the PFX, e.g. `web.pfx` |
| `-Password` | `certPassword` | If the PFX is password-protected | none | Password for the PFX |
| `-CertStoreLocation` | `certStoreLocation` | No | `Cert:\LocalMachine\My` | Target certificate store |

A parameter always wins over its environment variable.

### Choosing a certificate store

| Store path | Use for |
|---|---|
| `Cert:\LocalMachine\My` | Personal certificates with a private key for the computer (default). Typical for server auth, RDP, IIS, 802.1X machine certs |
| `Cert:\LocalMachine\WebHosting` | IIS web hosting certificates |
| `Cert:\LocalMachine\Root` | Trusted root CAs. Only appropriate if the PFX is a CA certificate. For a CA cert with no private key, a `.cer` file with `Import-Certificate` is usually the better choice |
| `Cert:\CurrentUser\My` | Personal certificates for the user running the script |

The path must match `Cert:\LocalMachine\<Store>` or `Cert:\CurrentUser\<Store>`; anything else is rejected.

## Usage

### Run directly in PowerShell

```powershell
.\Deploy-Certificate.ps1 -FileShare "\\fs01\certificates" -CertFileName "web.pfx" -Password "YourPfxPassword"
```

Install to a different store:

```powershell
.\Deploy-Certificate.ps1 -FileShare "\\fs01\certificates" -CertFileName "web.pfx" -Password "YourPfxPassword" -CertStoreLocation "Cert:\LocalMachine\WebHosting"
```

### Run from NinjaOne

1. Create a new script (PowerShell, run as **System**) and paste in the contents of the script file.
2. Add Script Variables with these names (the names must match exactly):

   | Variable name | Type | Notes |
   |---|---|---|
   | `fileShare` | String/Text | e.g. `\\fs01\certificates` |
   | `certFileName` | String/Text | e.g. `web.pfx` |
   | `certPassword` | String/Text | Enter at run time or store in a secure location rather than saving it in the script |
   | `certStoreLocation` | String/Text | Optional. Leave blank for `Cert:\LocalMachine\My` |

3. Run it against a test device first and check the activity output.

## Exit codes

| Code | Meaning |
|---|---|
| `0` | Certificate imported, or it was already installed |
| `1` | Missing input, invalid store path, file or share not reachable, wrong password, or import failure |

## Security notes

- **Never hardcode the PFX password** in the script. Pass it as a parameter or Script Variable. The original version had it in plain text.
- The script never writes the password to output.
- The PFX is copied locally only for the duration of the import and is always deleted afterward (in a `finally` block), even if the import fails.
- Restrict read access on the file share to the accounts or computers that need it. A PFX contains a private key.
- Consider the lifetime of whatever stores the password (RMM script variable history, logs, shell history).

## Running as SYSTEM (RMM context)

When the script runs as SYSTEM, it authenticates to the file share as the **computer account** (`DOMAIN\COMPUTERNAME$`), not as a user. If the copy fails with "not found or not reachable":

- Grant the computer accounts (or a domain computers group) read access on the share and NTFS folder.
- Or host the PFX somewhere the device can reach without a user context.
- Test the path from an elevated SYSTEM session (e.g. with PsExec `-s`) to reproduce what the RMM sees.

SYSTEM also has its own `CurrentUser` store, so `Cert:\CurrentUser\...` will not reach a logged-in user's certificates. Use `LocalMachine` stores for RMM deployments.

## Changes from the original script

| Issue in original | Fix |
|---|---|
| Hardcoded plain-text password | Password is a parameter or Script Variable |
| Hardcoded share, file name and store | All configurable by parameter or environment variable |
| Default store was `LocalMachine\Root`, wrong for a PFX with a private key | Defaults to `LocalMachine\My`; store path is validated |
| Failures exited with code 0 (RMM reported success) | Exits `1` on any failure |
| Import errors did not set a failing exit code | Handled, exits `1` |
| `C:\temp\` might not exist | Uses a unique folder under `%TEMP%`, created automatically |
| Cleanup could throw if the file was missing | Cleanup is silent and removes the whole temp folder |
| Re-imported the certificate on every run | Checks the thumbprint first and skips if present |
| No input validation | Checks required values, store path and source file existence |

## Troubleshooting

| Symptom | Likely cause |
|---|---|
| `Missing required value(s)` | Parameter or Script Variable not set, or variable name misspelled (names are case-insensitive for env vars but must match) |
| `Certificate file not found or file share not reachable` | Wrong path or file name, share offline, or the running account (often the computer account under SYSTEM) lacks access |
| `The specified network password is not correct` | Wrong PFX password |
| `Access is denied` on import | Script not running elevated, or targeting `LocalMachine` without admin rights |
| `Invalid CertStoreLocation` | Path does not match `Cert:\LocalMachine\<Store>` or `Cert:\CurrentUser\<Store>` |

## Verifying the result

```powershell
# List certificates in the default store
Get-ChildItem Cert:\LocalMachine\My | Select-Object Subject, Thumbprint, NotAfter

# Check for a specific thumbprint
Test-Path Cert:\LocalMachine\My\<THUMBPRINT>
```
