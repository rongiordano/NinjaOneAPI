# NinjaOne Windows OS Patch Compliance Report

`patch-report-api.ps1` generates an HTML patch compliance report for all managed Windows devices in a NinjaOne tenant. It runs centrally against the NinjaOne API from any workstation with internet access. No agent or endpoint execution is required.

## What it does

1. Authenticates to the NinjaOne API using OAuth2 client credentials.
2. Pulls OS patch installation history for the chosen date range.
3. Pulls operating system and computer system details for each device.
4. Joins them by device ID to add computer name, domain, OS and release version.
5. Writes a single self-contained HTML report.

### Report columns

| Column | Source |
|---|---|
| Patch ID | KB number from the API; falls back to a row counter if none |
| Bulletin ID | Derived from the patch name (see below) |
| Patch Description | Patch name from the API |
| Patch Status | `status` from the API (Installed / Failed / other values as returned) |
| Computer Name | `computer-systems` query |
| Domain | `computer-systems` query |
| Operating System | `operating-systems` query (name and architecture) |
| Service Pack | Built from OS name and release ID (for example, "Windows 10 Version 22H2 (64-bit)") |
| Deployed Date | `installedAt` timestamp converted to local time |
| Remarks | **Inferred by the script** from status |
| Patch Uninstallation | **Inferred by the script** from the patch name |

The footer includes a summary line: device count, total patches, installed count and failed count.

## Requirements

- Windows PowerShell 5.1 or PowerShell 7+
- Network access to your NinjaOne instance (HTTPS, port 443)
- A NinjaOne API client with:
  - **Grant type:** Client Credentials
  - **Scopes:** Monitoring and Management

To create the API client, go to **Administration > Apps > API > Client app IDs** in the NinjaOne console.

## Usage

```powershell
.\patch-report-api.ps1 -Instance "app.ninjarmm.com" -ClientId "YOUR_CLIENT_ID" -ClientSecret "YOUR_CLIENT_SECRET"
```

With options:

```powershell
.\patch-report-api.ps1 -Instance "app.ninjarmm.com" -ClientId "YOUR_CLIENT_ID" -ClientSecret "YOUR_CLIENT_SECRET" `
    -DaysBack 30 -DeviceFilter "org = 5" -OutputPath "C:\Reports\patches.html"
```

## Parameters

| Parameter | Required | Default | Description |
|---|---|---|---|
| `-Instance` | Yes | n/a | NinjaOne hostname, such as `app.ninjarmm.com`, `eu.ninjarmm.com` or `ca.ninjarmm.com`. A leading `https://` and trailing path are stripped. |
| `-ClientId` | Yes | n/a | OAuth2 client ID. |
| `-ClientSecret` | Yes | n/a | OAuth2 client secret. |
| `-DaysBack` | No | `90` | Days of patch history to include. |
| `-OutputPath` | No | `.\PatchComplianceReport_<yyyy-MM-dd>.html` | Where to write the HTML file. |
| `-DeviceFilter` | No | none | NinjaOne device filter expression (the `df` query parameter), for example `org = 5` or `class in (WINDOWS_WORKSTATION, WINDOWS_SERVER)`. Applied to all queries. |
| `-PageSize` | No | `500` | Page size for cursor pagination. |

## API endpoints used

All under `https://<Instance>/api/v2/`:

- `queries/os-patch-installs` (filtered by `installedAfter` and `installedBefore`, format `yyyyMMdd`)
- `queries/operating-systems`
- `queries/computer-systems`

Authentication: `POST https://<Instance>/ws/oauth/token`

## How it behaves

- **Pagination:** follows the cursor returned by each query until the last page. It stops on a short or empty page, or if a cursor repeats, so it cannot loop forever.
- **Retries:** HTTP 429 and 5xx responses are retried with exponential backoff (up to 6 attempts, 60 s max wait). An HTTP 401 triggers one re-authentication.
- **TLS:** TLS 1.2 is enabled for Windows PowerShell 5.1.
- **Filtering:** Microsoft Defender definition updates ("Security Intelligence Update for Microsoft Defender" and "Update for Microsoft Defender Antivirus") are excluded.
- **Sorting:** rows are sorted by deployed date, newest first.
- **HTML safety:** all values are HTML-encoded.

### Bulletin ID rules

| Patch name contains | Bulletin ID |
|---|---|
| `YYYY-MM` (month 1-12) | `MSYY-MON`, for example `MS26-NOV` |
| Malicious Software Removal Tool with `vX.Y` | `MSRT-XY` |
| Malicious Software Removal Tool, no version | `MSRT` |
| Microsoft Edge | `MS-EDGE` |
| WebView2 | `MSWU-WV2` |
| anything else | `--` |

## Limitations

- **Remarks** are set by the script from the status: "The operation completed successfully." for Installed and "The operation failed." for Failed. They are not detailed error messages from NinjaOne.
- **Patch Uninstallation** is a name-based heuristic. Patches matching .NET Framework, Malicious Software Removal, Definition Update, Antimalware, Store app, WebView2, Microsoft Edge or driver are marked "Not Supported", and everything else is marked "Supported". Do not present it as authoritative in customer-facing reports.
- **No organization column.** In a multi-organization tenant you cannot tell which client a row belongs to. Use `-DeviceFilter "org = <id>"` to run one report per organization, or extend the script to join the `devices` endpoint.
- **Service Pack** is built from the OS release ID. Devices with no release ID show `--`.
- Devices that appear in patch history but not in the OS or computer system queries show `--` for name, domain and OS.
- The date filter format (`yyyyMMdd`) should be confirmed against your instance's `/apidocs` if results look unfiltered.

## Security notes

- `-ClientSecret` is passed on the command line, so it is saved in PowerShell history. Clear it afterward with `Clear-History`, and delete the PSReadLine history file if you use it (`(Get-PSReadLineOption).HistorySavePath`).
- Wrap secrets containing `$` or backticks in single quotes so PowerShell does not expand them.
- Grant the API client only the scopes it needs (Monitoring and Management), and rotate or delete the client when it is no longer used.
- The report contains computer names, domains and patch status. Treat it as internal data.

## Troubleshooting

| Symptom | Likely cause and fix |
|---|---|
| "Running scripts is disabled on this system" | Run `Unblock-File .\patch-report-api.ps1`. If that is not enough, run `powershell -ExecutionPolicy Bypass -File .\patch-report-api.ps1 ...` for that session. |
| "Failed to authenticate to NinjaOne API" | Check the instance hostname and region, the client ID and secret, and that the API client uses the Client Credentials grant with Monitoring and Management scopes. |
| HTTP 403 on a query | The API client is missing a required scope. |
| Report is empty | No patch installs in the date range, a `-DeviceFilter` that matches nothing, or a date filter problem. Try a larger `-DaysBack`. |
| Many rows show `--` for name, domain or OS | The device was filtered out of the OS or computer system queries, or those fields are not populated in NinjaOne. |
| Run is slow on a large tenant | Expected on a first pull of long history. Reduce `-DaysBack` or scope with `-DeviceFilter`. |
