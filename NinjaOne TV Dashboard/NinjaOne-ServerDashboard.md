# NinjaOne Server Dashboard

`NinjaOne-ServerDashboard.ps1` is a PowerShell script that polls the NinjaOne API on a timer and writes a self-refreshing, dark-themed HTML dashboard. Leave the page open in a browser and it reloads itself (meta refresh) every time the script rewrites the file.

The NinjaOne instance (region) is **not hard-coded**. You must supply it with `-Instance` or the `NINJA_INSTANCE` environment variable.

---

## Requirements

| Item | Detail |
|---|---|
| PowerShell | Windows PowerShell 5.1 or PowerShell 7+ |
| Network | Outbound HTTPS (443) to your NinjaOne instance host |
| NinjaOne | An API client app (see below) |
| Browser | Any modern browser to view the generated HTML |

## 1. Create the NinjaOne API client (one time)

In the NinjaOne console go to **Administration > Apps > API > Client app IDs > Add client app** and set:

- **Application platform:** API Services (machine-to-machine)
- **Scopes:** Monitoring
- **Allowed grant types:** Client Credentials

Save it and copy the **Client ID** and **Client Secret**.

## 2. Find your instance host

Use the host name you see in the browser when logged in to NinjaOne:

| Region | Host |
|---|---|
| US | `app.ninjarmm.com` |
| US2 | `us2.ninjarmm.com` |
| Canada | `ca.ninjarmm.com` |
| EU | `eu.ninjarmm.com` |
| Oceania | `oc.ninjarmm.com` |
| Custom / vanity | your own host, e.g. `yourcompany.rmmservice.com` |

A leading `https://` and trailing `/` are stripped automatically, so `https://ca.ninjarmm.com/` also works.

## 3. Run it

Open PowerShell in the folder containing the script. If script execution is blocked, allow it for the current session only:

```powershell
Set-ExecutionPolicy -Scope Process Bypass
```

**Quick start (everything on the command line):**

```powershell
.\NinjaOne-ServerDashboard.ps1 -Instance ca.ninjarmm.com -ClientId 'xxxx' -ClientSecret 'yyyy' -OpenBrowser
```

**Recommended (credentials in environment variables, not on the command line):**

```powershell
$env:NINJA_INSTANCE      = 'app.ninjarmm.com'
$env:NINJA_CLIENT_ID     = 'xxxx'
$env:NINJA_CLIENT_SECRET = 'yyyy'
.\NinjaOne-ServerDashboard.ps1 -OpenBrowser
```

**One-shot run with custom interval and output path:**

```powershell
.\NinjaOne-ServerDashboard.ps1 -Instance eu.ninjarmm.com -RefreshSeconds 60 -OutputPath C:\Dashboards\ninja.html -Once
```

Without `-Once` the script loops until you press **Ctrl+C**. The console shows the instance, output path, and a line for each refresh.

## Parameters

| Parameter | Default | Description |
|---|---|---|
| `-Instance` | `$env:NINJA_INSTANCE` | **Required.** NinjaOne host name. The script stops with an error if neither this nor the env var is set. |
| `-ClientId` | `$env:NINJA_CLIENT_ID` | API client ID. Required. |
| `-ClientSecret` | `$env:NINJA_CLIENT_SECRET` | API client secret. Required. |
| `-OutputPath` | `NinjaOne-Server-Dashboard.html` next to the script | Where the HTML file is written. |
| `-RefreshSeconds` | `30` | Polling and page-reload interval. |
| `-NodeClasses` | `WINDOWS_SERVER,LINUX_SERVER,MAC_SERVER` | Device classes treated as servers. |
| `-OpenBrowser` | off | Open the HTML file in the default browser on the first refresh. |
| `-Once` | off | Refresh once and exit (testing, scheduled tasks). |

### Validation and error messages

- **No instance supplied:** `No NinjaOne instance specified...` with an example command.
- **Malformed host:** `Instance '...' does not look like a valid host name`.
- **Missing credentials:** `ClientId and ClientSecret are required`.
- **Token failure:** the message includes the exact token URL and the API's response, which usually points to a wrong instance, client ID/secret, or missing scope.

## What the dashboard shows

| Section | Contents |
|---|---|
| Servers | Health, online status, alert badges, reboot pending, uptime, disk usage per volume, backup status, pending/failed patches, last patch scan/apply |
| All Servers vs Healthy | Donut of NinjaOne health status |
| Online vs Offline | Donut of server availability |
| OS Patching Compliance | Fully patched vs not, enablement %, failed scans, no scan in 30 days |
| OS / Software Patches Installed | Installed, approved, failed, pending (installed = last 90 days) |
| NMS Devices | Up/down donut and a table of devices that are down |
| Cloud Monitors | Up/down donut and monitors in an alert state |
| Backup Overview | Last job and integrity-check results, local and cloud storage |
| BitLocker | Windows desktops and laptops with BitLocker enabled |
| Threats | Active, quarantined and blocked AV/EDR threats |
| Healthy vs Unhealthy by Threat | Servers with an active threat count as unhealthy |
| Maintenance Mode | Devices (all classes) in or scheduled for maintenance, and suppressed features |
| Ticketing | Counts per status and child status, unassigned tickets (cached 5 min) |
| Active Alerts | Per-server alert list with severity filter checkboxes |

Layout tips: sections collapse, resize and can be dragged by the grip icon. Positions and sizes persist in the browser's local storage; use **Reset layout** to restore defaults.

### Health logic

The Health column uses NinjaOne's own health status (Healthy / Needs attention / Unhealthy / Unknown). If the health query returns nothing, it falls back to a derived value: Offline, Critical (critical/major alert), Warning (other alert, failed patch or reboot pending), or Healthy.

## Notes and behaviour

- **Partial data:** if an individual section's API call fails (for example a missing scope or an unavailable feature), a yellow "Partial data" banner appears and the rest of the dashboard still renders.
- **Token handling:** the OAuth token is cached and renewed shortly before expiry. A failed refresh clears it so the next cycle re-authenticates.
- **Atomic writes:** the HTML is written to a `.tmp` file and then moved into place, so the browser never loads a half-written page.
- **Cached sections:** ticketing, backup usage and BitLocker are re-read every 5 minutes rather than every refresh.
- **Large tenants:** the first refresh can take a while. Increase `-RefreshSeconds` if a cycle takes longer than the interval.

## Running unattended

For a permanently running dashboard, use Task Scheduler with an action such as:

```
Program:   powershell.exe
Arguments: -NoProfile -ExecutionPolicy Bypass -File "C:\Dashboards\NinjaOne-ServerDashboard.ps1" -Instance app.ninjarmm.com -OutputPath "C:\inetpub\wwwroot\ninja.html"
```

Supply `NINJA_CLIENT_ID` and `NINJA_CLIENT_SECRET` as machine/user environment variables so the secret is not stored in the task arguments. Serve the HTML file from a web server if others need to view it. The page contains tenant data and no authentication of its own, so restrict access accordingly.

## Troubleshooting

| Symptom | Likely cause |
|---|---|
| `No NinjaOne instance specified` | Pass `-Instance` or set `NINJA_INSTANCE`. |
| `TOKEN request ... failed` (401/400) | Wrong instance for your tenant, wrong client ID/secret, or the client app lacks the Client Credentials grant. |
| `API call ... failed` (403) | The API client is missing the Monitoring scope. |
| Dashboard shows 0 servers | `-NodeClasses` does not match your device classes, or the client has no access to those organizations. |
| Script blocked from running | `Set-ExecutionPolicy -Scope Process Bypass`. |
| Sections say "unavailable" | See the Partial data banner for the underlying error. |

## Change log

- Removed the hard-coded default `app.ninjarmm.com`. The instance is now required via `-Instance` or `NINJA_INSTANCE`, with input normalisation and validation.
- Added full usage instructions and examples to the script header (`Get-Help .\NinjaOne-ServerDashboard.ps1 -Full` now works).
- Console start-up line now prints the instance in use.
