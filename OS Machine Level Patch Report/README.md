# Get-NinjaOnePatchReport

Generates a self-contained HTML patch report from NinjaOne for Windows, macOS and Linux servers and workstations.

The report shows, per device, the number of pending, approved, failed and installed patches, along with patch names and KB numbers. It includes summary cards, a donut chart, a search box, filters and click-to-sort columns.

> **Status:** The script authenticates, finds devices and downloads patch data in testing against one NinjaOne instance. The patch query endpoints and the exact meaning of each patch status have not been verified in every environment. Compare a device or two against the NinjaOne console the first time you use it.

---

## Contents

- [Requirements](#requirements)
- [One-time setup: create an API client](#one-time-setup-create-an-api-client)
- [Quick start](#quick-start)
- [Parameters](#parameters)
- [Examples](#examples)
- [Supplying credentials](#supplying-credentials)
- [Which devices are included](#which-devices-are-included)
- [Reading the report](#reading-the-report)
- [How it works](#how-it-works)
- [Troubleshooting](#troubleshooting)
- [Security notes](#security-notes)
- [Limitations](#limitations)

---

## Requirements

- Windows PowerShell 5.1 or PowerShell 7+ (Windows, macOS or Linux)
- A NinjaOne API client app using the **Client Credentials** grant, with the **Monitoring** and **Management** scopes
- Outbound HTTPS access to your NinjaOne instance

## One-time setup: create an API client

1. Sign in to NinjaOne as an administrator.
2. Go to **Administration > Apps > API > Client app IDs** and add a client app.
3. Set the application platform to **API Services (machine-to-machine)**.
4. Under allowed grant types, select **Client Credentials**.
5. Under scopes, select **Monitoring** and **Management**.
6. Save, then copy the **Client ID** and **Client Secret**. The secret is only shown once.

Menu names can differ slightly between NinjaOne versions.

## Quick start

```powershell
cd "C:\Scripts\Patch Reports"
Unblock-File .\Get-NinjaOnePatchReport.ps1      # only needed for downloaded files
.\Get-NinjaOnePatchReport.ps1 -ClientId "YOUR_ID" -ClientSecret "YOUR_SECRET" -Open
```

If PowerShell reports that scripts are disabled, allow them for the current session only:

```powershell
Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
```

The script prints its progress and then the path of the HTML report. Open that file in any browser, or add `-Open` to have the script do it for you.

## Parameters

| Parameter | Type | Default | Description |
|---|---|---|---|
| `-ClientId` | string | `$env:NINJA_CLIENT_ID` | NinjaOne API Client ID. Prompts if not supplied. |
| `-ClientSecret` | string | `$env:NINJA_CLIENT_SECRET` | NinjaOne API Client Secret, as plain text. Prompts (hidden input) if not supplied. |
| `-Instance` | string | `$env:NINJA_INSTANCE`, else `app.ninjarmm.com` | NinjaOne regional host. A leading `https://` and trailing slash are tolerated. |
| `-OrganizationId` | int | `0` | Limit the report to one organization. `0` means every organization the API client can see. |
| `-OutputPath` | string | `NinjaOne-PatchReport-<yyyy-MM-dd_HHmm>.html` in the current directory | Full path of the HTML file to create. |
| `-Open` | switch | off | Open the finished report in the default browser. Leave off for servers and scheduled tasks. |

### Regional instances

Use the host you sign in to NinjaOne with.

| Region | Host |
|---|---|
| US (default) | `app.ninjarmm.com` |
| US2 | `us2.ninjarmm.com` |
| Canada | `ca.ninjarmm.com` |
| EU | `eu.ninjarmm.com` |
| Oceania | `oc.ninjarmm.com` |

## Examples

```powershell
# All organizations, saved in the current directory
.\Get-NinjaOnePatchReport.ps1 -ClientId "abc123" -ClientSecret "s3cr3t"

# Open the report in the browser when finished
.\Get-NinjaOnePatchReport.ps1 -ClientId "abc123" -ClientSecret "s3cr3t" -Open

# One organization on the EU instance
.\Get-NinjaOnePatchReport.ps1 -Instance eu.ninjarmm.com -ClientId "abc123" -ClientSecret "s3cr3t" -OrganizationId 5

# Save to a specific location
.\Get-NinjaOnePatchReport.ps1 -ClientId "abc123" -ClientSecret "s3cr3t" -OutputPath "C:\Reports\Patches.html" -Open

# Credentials from environment variables
$env:NINJA_CLIENT_ID     = "abc123"
$env:NINJA_CLIENT_SECRET = "s3cr3t"
.\Get-NinjaOnePatchReport.ps1 -OrganizationId 5

# No parameters: prompts for the Client ID and Client Secret
.\Get-NinjaOnePatchReport.ps1
```

The `abc123` and `s3cr3t` values are placeholders. Use your own.

## Supplying credentials

The script resolves credentials in this order:

1. The `-ClientId` and `-ClientSecret` parameters
2. The `NINJA_CLIENT_ID` and `NINJA_CLIENT_SECRET` environment variables
3. An interactive prompt (the secret is entered as hidden input)

No credentials are stored in the script.

## Which devices are included

NinjaOne labels every device with a `nodeClass`. The report **includes**:

| nodeClass | Shown in report as |
|---|---|
| `WINDOWS_SERVER` | Windows / Server |
| `WINDOWS_WORKSTATION` | Windows / Workstation |
| `MAC` | macOS / Workstation |
| `MAC_SERVER` | macOS / Server |
| `MAC_WORKSTATION` | macOS / Workstation |
| `LINUX_SERVER` | Linux / Server |
| `LINUX_WORKSTATION` | Linux / Workstation |

It **skips** everything else, including:

| nodeClass | What it is |
|---|---|
| `ANDROID`, `APPLE_IOS`, `APPLE_IPADOS` | Mobile devices (MDM-managed) |
| `CHROMEOS` | Chromebooks |
| `NMS_*` | Agentless network and SNMP devices (switches, printers, NAS, and so on) |
| `CLOUD_MONITOR_TARGET` | Cloud monitors and port scans |
| `UNMANAGED_DEVICE` | Unmanaged assets |

The "included" list and the skipped types above were confirmed against a live instance. Hypervisor types and others may exist in your environment. If the filter leaves no devices, the script prints the `nodeClass` values the API returned.

To change the list, edit `$AllowedNodeClasses` near the top of the script (just below the parameter block). If you add a new OS family, also add a label to the OS and type `switch` statements in the main section. Mobile and ChromeOS devices have no OS patch data in NinjaOne, so adding them would only produce rows of zeros.

## Reading the report

**Summary cards** at the top show the number of devices scanned and the totals for pending, installed, approved and failed patches.

**Table columns**

| Column | Meaning |
|---|---|
| Hostname / Display Name | System name and display name from NinjaOne |
| OS / Type | Windows, macOS or Linux; Server or Workstation |
| Pending | Patches NinjaOne has identified that are not yet approved or installed |
| Installed | Patches NinjaOne has recorded as installed (all-time, no date filter) |
| Approved | Patches approved for install but not yet installed |
| Failed | Patches whose install attempt failed |
| Patch Names / KB Numbers | Names and KB IDs of pending, approved and failed patches. Installed patches are not listed. Windows KB numbers link to Microsoft Support. |

**Count colors**
- Pending: yellow for 1 to 10, red for more than 10, green for none
- Approved: yellow if any, green for none
- Failed: red if any, green for none

**Interaction**
- Rows start sorted by pending count, highest first. Click any column header to re-sort.
- The search box matches hostnames, patch names and KB numbers.
- Filter buttons: All, Has Pending, Has Failed, Windows, macOS, Linux.

**Snapshot:** the report reflects NinjaOne's data at the moment the script ran. Re-run the script to refresh it.

## How it works

1. Authenticates with the OAuth 2.0 client credentials flow (`/ws/oauth/token`, scope `monitoring management`). The token is refreshed automatically before it expires.
2. Lists devices with `GET /v2/devices` (optionally filtered by organization) and keeps the device types listed above.
3. Retrieves patch data using the organization-wide query endpoints, following each response's cursor until it is exhausted:
   - `GET /v2/queries/os-patches?status=PENDING`
   - `GET /v2/queries/os-patches?status=APPROVED`
   - `GET /v2/queries/os-patches?status=FAILED`
   - `GET /v2/queries/os-patch-installs?status=INSTALLED`
4. Groups the patch records by device and builds the HTML report.

Because the patch queries are organization-wide, the number of API calls does not grow with the number of devices.

The script retries with backoff on HTTP 429 and 5xx responses, and re-authenticates on HTTP 401. Other errors stop the script and print the error, the failing line and the call stack.

## Troubleshooting

| Symptom | Likely cause and fix |
|---|---|
| `Client app not exist` or authentication failed | Wrong Client ID or Secret, or the wrong `-Instance` for your region. Check you did not leave placeholder values in the command. |
| Scripts are disabled on this system | `Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass` |
| `No matching devices found` | No Windows, Mac or Linux servers or workstations are visible to the API client. The script lists the device types it did find. |
| HTTP 401 or 403 | The API client lacks the Monitoring or Management scope, or the Client Credentials grant type. |
| HTTP 404 on a `/v2/queries/...` call | That endpoint is not available on your NinjaOne version or tenant. Note the exact URL in the error. |
| Slow run, or HTTP 429 messages | NinjaOne is rate limiting. The script waits and retries automatically. |
| Installed count is very large | It counts every installed patch NinjaOne has on record. See [Limitations](#limitations). |
| Counts differ from the NinjaOne console | Compare one device's patch tab against the report and check how NinjaOne defines each status in your version. |

## Security notes

- **Do not commit real credentials** to the script or to source control.
- A secret typed on the command line can end up in your shell history. For scripted or scheduled use, prefer environment variables or a secrets store.
- Anyone with the Client ID and Secret can authenticate to your NinjaOne tenant with the scopes granted to that API client. Use a dedicated client with only the scopes this script needs, and rotate the secret if it is ever exposed.
- The report contains hostnames, patch names and KB numbers. Treat the HTML file as internal data.

## Limitations

- **Installed is all-time.** There is no date filter, so on older environments the count is large and can dominate the donut chart. A date window (for example, installed in the last 30 days) can be added.
- **Only the listed device types are reported.** Mobile devices, ChromeOS, network devices and unmanaged assets are skipped by design.
- **Point-in-time snapshot.** The script does not store history or trends.
- **Endpoint behavior is not verified everywhere.** The patch query parameters are based on the NinjaOne API documentation and one test environment.
- **The report loads web fonts from Google Fonts.** On a machine without internet access the report still works and falls back to system fonts.
