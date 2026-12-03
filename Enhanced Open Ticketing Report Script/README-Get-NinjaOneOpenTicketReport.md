# Get-NinjaOneTicketReport.ps1

Builds a filterable, self-contained HTML report of open NinjaOne tickets, summarised by board. It talks to the NinjaOne Public API with a read-only API client, so it works for any tenant: you supply your own instance host, client ID and client secret.

## Contents

- [What the report shows](#what-the-report-shows)
- [Requirements](#requirements)
- [Setup](#setup)
- [Running the script](#running-the-script)
- [Parameters](#parameters)
- [Examples](#examples)
- [Reading the report](#reading-the-report)
- [How tickets, boards and statuses are handled](#how-tickets-boards-and-statuses-are-handled)
- [Scheduling it](#scheduling-it)
- [Troubleshooting](#troubleshooting)
- [Security notes](#security-notes)
- [Known limitations](#known-limitations)
- [API endpoints used](#api-endpoints-used)

## What the report shows

- **Stat cards:** total tickets, plus New, Open, Waiting, Paused, Other (custom statuses), Critical and High.
- **Board cards:** one per board with a ticket count and a status breakdown. Click a card to filter the table to that board.
- **Ticket table:** ID (links to the ticket in NinjaOne), subject, status, priority, severity, board, assignee, created date, last comment, and age. Every numeric and date column sorts correctly, and there is a search box and status filter buttons.
- **Status breakdown:** a donut chart with a legend and percentages.

## Requirements

- Windows PowerShell 5.1 or PowerShell 7+ (Windows, macOS or Linux).
- A NinjaOne API client that uses the **Client Credentials** grant and can read ticketing data.
- Network access to your NinjaOne instance. The finished report loads two Google Fonts files; offline it falls back to system fonts.

## Setup

1. **Create an API client** in NinjaOne: *Administration > Apps > API > Client app IDs > Add* (menu names can vary slightly between NinjaOne versions).
   - Application platform: **API Services (machine-to-machine)**
   - Allowed grant types: **Client Credentials**
   - Scopes: **Monitoring** and **Management**
2. **Copy the Client ID and Client Secret.** The secret is shown only once.
3. **Find your instance host.** It is the host you use to log in:

   | Region | Host |
   |---|---|
   | US | `app.ninjarmm.com` |
   | US2 | `us2.ninjarmm.com` |
   | EU | `eu.ninjarmm.com` |
   | Canada | `ca.ninjarmm.com` |
   | Oceania | `oc.ninjarmm.com` |
   | Custom domain | your own host name |

4. **Allow the script to run** if your execution policy blocks it:

   ```powershell
   Set-ExecutionPolicy -Scope Process Bypass     # this PowerShell window only
   Unblock-File .\Get-NinjaOneTicketReport.ps1   # if the file was downloaded
   ```

## Running the script

Open PowerShell in the folder containing the script.

**Recommended: prompt for the secret** so it never lands in your shell history:

```powershell
.\Get-NinjaOneTicketReport.ps1 -Instance app.ninjarmm.com -ClientId "YOUR_CLIENT_ID" `
    -ClientSecret (Read-Host "Client secret" -AsSecureString)
```

**Fully interactive:** run it with no parameters and it asks for anything missing.

```powershell
.\Get-NinjaOneTicketReport.ps1
```

**Environment variables** (useful for scheduled tasks):

```powershell
$env:NINJA_INSTANCE      = "app.ninjarmm.com"
$env:NINJA_CLIENT_ID     = "YOUR_CLIENT_ID"
$env:NINJA_CLIENT_SECRET = "YOUR_CLIENT_SECRET"
.\Get-NinjaOneTicketReport.ps1 -NoOpen
```

**Inline secret** (works, but the secret stays in your history):

```powershell
.\Get-NinjaOneTicketReport.ps1 -Instance app.ninjarmm.com -ClientId "YOUR_CLIENT_ID" -ClientSecret "YOUR_CLIENT_SECRET"
```

When it finishes, the report is saved as `NinjaOne-TicketReport-<yyyy-MM-dd_HHmm>.html` in the current folder and opens in your default browser.

You can also read the built-in help any time:

```powershell
Get-Help .\Get-NinjaOneTicketReport.ps1 -Full
```

## Parameters

| Parameter | Default | Description |
|---|---|---|
| `-Instance` | `$env:NINJA_INSTANCE` | NinjaOne host, for example `app.ninjarmm.com`. A leading `https://` is ignored. Prompted for if missing. |
| `-ClientId` | `$env:NINJA_CLIENT_ID` | API client ID. Prompted for if missing. |
| `-ClientSecret` | `$env:NINJA_CLIENT_SECRET` | API client secret (SecureString or plain text). Prompted for securely if missing. |
| `-Scope` | `monitoring management` | OAuth scopes to request. |
| `-OutputPath` | `NinjaOne-TicketReport-<timestamp>.html` in the current folder | File or folder for the report. If you pass an existing folder, the file is created inside it. |
| `-Statuses` | *(empty)* | Optional allow-list of statuses (case-insensitive, exact match). Empty means include every status except those in `-ExcludeStatuses`. |
| `-ExcludeStatuses` | `*CLOSED*`, `RESOLVED` | Statuses to leave out (case-insensitive, `*` and `?` wildcards). The default hides any status containing the word CLOSED, such as `Closed` or `Closed - No Response`. Add closed-type custom statuses here. |
| `-ExcludeBoards` | `My tickets` | Boards to ignore. Pass `@()` to include all boards. |
| `-SystemBoards` | `Unassigned tickets`, `All tickets`, `Open tickets`, `My tickets` | Built-in catch-all boards. A ticket's Board column shows only its other boards when it has any. |
| `-PageSize` | `200` | Tickets requested per API page (1-1000). Lower it if you hit JSON size limits on Windows PowerShell 5.1. |
| `-SkipLastComment` | off | Skips the per-ticket log lookup. Much faster; the Last Comment column is empty. |
| `-NoOpen` | off | Does not open the report in the browser when finished. |
| `-DumpRaw` | off | Saves the raw API responses to a `NinjaOne-RawDump-<timestamp>` folder for troubleshooting. |

## Examples

Basic run with a secure secret prompt:

```powershell
.\Get-NinjaOneTicketReport.ps1 -Instance app.ninjarmm.com -ClientId "YOUR_CLIENT_ID"
```

EU tenant, fast run, saved to a folder, browser not opened:

```powershell
.\Get-NinjaOneTicketReport.ps1 -Instance eu.ninjarmm.com -ClientId "YOUR_CLIENT_ID" `
    -ClientSecret (Read-Host -AsSecureString) -OutputPath C:\Reports -NoOpen -SkipLastComment
```

Hide extra closed-type custom statuses:

```powershell
.\Get-NinjaOneTicketReport.ps1 -Instance app.ninjarmm.com -ClientId "YOUR_CLIENT_ID" `
    -ClientSecret (Read-Host -AsSecureString) -ExcludeStatuses '*CLOSED*',RESOLVED,COMPLETED,CANCELLED
```

Only include specific statuses (allow-list mode):

```powershell
.\Get-NinjaOneTicketReport.ps1 -Instance app.ninjarmm.com -ClientId "YOUR_CLIENT_ID" `
    -ClientSecret (Read-Host -AsSecureString) -Statuses NEW,OPEN,'IN PROGRESS'
```

Include every board, including "My tickets" (which will show 0 for an API client):

```powershell
.\Get-NinjaOneTicketReport.ps1 -Instance app.ninjarmm.com -ClientId "YOUR_CLIENT_ID" `
    -ClientSecret (Read-Host -AsSecureString) -ExcludeBoards @()
```

Troubleshooting run that also saves the raw API responses:

```powershell
.\Get-NinjaOneTicketReport.ps1 -Instance app.ninjarmm.com -ClientId "YOUR_CLIENT_ID" `
    -ClientSecret (Read-Host -AsSecureString) -DumpRaw
```

## Reading the report

**Console output** during a run looks like this:

```
Found 5 board(s): Open tickets, Priority Support, All tickets, Facilities, Unassigned tickets
  Board 'Facilities' (ID 1001)  -> 2 ticket(s)
     statuses: CLOSED x1, NEW x1
  Skipped (excluded or not in -Statuses): CLOSED x33
  Other statuses included: IN PROGRESS x4
Tickets included in report: 61
```

- `-> N ticket(s)` is how many tickets the board returned before any status filtering.
- `statuses:` shows the statuses on that board, as the API returned them.
- `Skipped` lists what was excluded and why you may see fewer tickets than in NinjaOne.
- `Other statuses included` lists the custom statuses counted as **Other**.

**In the HTML report:**

- **Age** is days since the ticket was created: green under 7 days, yellow 7-13, red 14 or more.
- **Last Comment** is the time of the newest comment or log entry on the ticket.
- **Assignee** reads "Unassigned" when no technician is set.
- **Board** shows the ticket's custom boards when it has any, otherwise its first built-in board. Filters and board cards use every board the ticket belongs to.
- Rows sort by priority (Critical first) then by age, until you click a column header.

## How tickets, boards and statuses are handled

- **Tickets are found by running boards.** A board is a saved filter, so each board returns only the tickets matching it. A ticket that matches no board is never seen.
- **A ticket on several boards counts on each of them** but appears once in the table and once in the totals.
- **Only boards the API client can see are returned.** If a board is private or restricted, it may be missing from the list.
- **"My tickets"** is tied to the logged-in technician. An API client has no technician identity, so it is always empty and is skipped by default.
- **Statuses:** everything is included except `-ExcludeStatuses` (by default anything containing CLOSED, plus RESOLVED). New, Open, Paused and any status starting with "Waiting" get their own counts; everything else is **Other**. A blank status shows as `UNKNOWN`.
- **Dates** are shown in the local time of the machine running the script.

## Scheduling it

Run it unattended from Windows Task Scheduler with environment variables for the credentials (set them for the account that runs the task, or read them from a secret vault in a small wrapper script):

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "C:\Scripts\Get-NinjaOneTicketReport.ps1" -NoOpen -SkipLastComment -OutputPath "C:\Reports"
```

Use `-NoOpen` so the task does not try to open a browser.

## Troubleshooting

| Symptom | Likely cause and fix |
|---|---|
| `Authentication failed` | Wrong region host, client ID or secret, or the client lacks the Client Credentials grant or the Monitoring/Management scopes. |
| `No boards returned` | The API client does not have access to ticketing. Check its permissions. |
| A board you see in NinjaOne is missing from `Found N board(s)` | The client cannot see it, or it is listed in `-ExcludeBoards`. Run with `-DumpRaw` and check `boards.json`. |
| A board card shows 0 but tickets exist | Check the `statuses:` and `Skipped` lines. The tickets may be closed-type and excluded on purpose. Run with `-DumpRaw` to see the raw response. |
| `My tickets` shows 0 | Expected for an API client. See the section above. |
| Fewer tickets than the NinjaOne UI | Closed-type statuses are excluded, or the tickets are on boards the client cannot see, or on no board. |
| A custom status is missing | It is in `-ExcludeStatuses`, or you used `-Statuses` and did not list it. |
| The run is slow | Use `-SkipLastComment`. Otherwise the script makes one extra call per ticket. |
| JSON or size errors on Windows PowerShell 5.1 | Lower `-PageSize`, for example `-PageSize 100`. |
| Script blocked by PowerShell | See the execution policy commands under [Setup](#setup). |

## Security notes

- Treat the client secret like a password. Prefer the secure prompt or a secret vault over typing it inline.
- The script only reads data. Its one POST is the board "run" query, which does not modify anything.
- The report and any `-DumpRaw` folder contain ticket data. Store and share them accordingly.
- The secret and token are cleared from the script's memory when it finishes.

## Known limitations

- Tickets that match no board are not included.
- Board visibility depends on the API client's permissions.
- Assignee names come from the technicians list; a ticket assigned to someone outside it shows as `User <id>`.
- Per-ticket log lookups make large tenants slower unless you use `-SkipLastComment`.
- Timestamps are assumed to be Unix epoch seconds, as the NinjaOne API returns them.

## API endpoints used

| Method | Endpoint | Purpose |
|---|---|---|
| POST | `/ws/oauth/token` | Authentication (client credentials) |
| GET | `/v2/ticketing/trigger/boards` | List boards |
| POST | `/v2/ticketing/trigger/board/{id}/run` | Tickets on a board (cursor paged) |
| GET | `/v2/user/technicians` | Technician names for assignees |
| GET | `/v2/ticketing/ticket/{id}` | Assignee, only if the board response lacks it |
| GET | `/v2/ticketing/ticket/{id}/log-entry` | Last comment time (skipped with `-SkipLastComment`) |

NinjaOne's own API reference is available at `https://<your-instance>/apidocs/`.
