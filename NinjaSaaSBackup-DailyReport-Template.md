# NinjaSaaSBackup-DailyReport-Template.ps1

A PowerShell script that builds a daily success/failure report for **NinjaOne SaaS Backup** using the reseller REST API (v1.0.0). It checks every organization under your reseller account, classifies each backup item, and writes an HTML report and a CSV. It can also email the report.

This is the template version: it contains no tokens. Enter your own before running.

---

## Contents

1. [What it does](#what-it-does)
2. [Requirements](#requirements)
3. [Setup](#setup)
4. [Running the script](#running-the-script)
5. [Parameters](#parameters)
6. [Output](#output)
7. [How items are classified](#how-items-are-classified)
8. [Scheduling a daily run](#scheduling-a-daily-run)
9. [Emailing the report](#emailing-the-report)
10. [Troubleshooting](#troubleshooting)
11. [API endpoints used](#api-endpoints-used)
12. [Security notes](#security-notes)
13. [Known limitations](#known-limitations)

---

## What it does

1. Calls `GET /users` with the reseller admin token to list every organization and its own authentication token.
2. For each organization, collects backup status for these services:

   | Service name | Endpoint(s) |
   |---|---|
   | `Email` | `/accounts` |
   | `OneDrive` | `/onedrives` |
   | `Calendar` | `/calendars` |
   | `Contact` | `/contacts` |
   | `Task` | `/tasks` |
   | `SharePoint` | `/sharepoints/domains`, then `/sharepoints/domains/{id}/sites` |
   | `SharedDrive` | `/shareddrives/domains`, then `/shareddrives/domains/{id}/drives` |
   | `Teams` | `/teams_and_groups/domains`, then `/teams_and_groups/domains/{id}/teams` |

3. Classifies every item as Success, Failed, Stale, Running, NoBackupYet or Deactivated.
4. Writes a dated HTML report (with a light/dark toggle) and a CSV of every item.
5. Optionally emails the report with the CSV attached.

The script only makes `GET` requests. It does not change anything in your backup environment.

## Requirements

- Windows PowerShell 5.1 or PowerShell 7+
- Network access to your SaaS Backup API host (HTTPS)
- A **Reseller Token** and a **reseller admin token** for your account
- Permission to run scripts (see [Execution policy](#script-is-not-digitally-signed))

## Setup

### 1. Enter your tokens

Open the script and find the `param( ... )` block near the top. Replace each `ENTER_YOUR_TOKEN_HERE`:

| Parameter | Put here | Notes |
|---|---|---|
| `$ResellerToken` | Your **Reseller Token** | Sent as the `X-Reseller-Token` header |
| `$AdminToken` | Your reseller admin token (the **Authentication Token** in the setup that was tested) | Used for `GET /users`; sent as `X-Access-Token` |
| `$AltAdminToken` | Optional second token (the **Secret Token**) | Only tried if `$AdminToken` gets HTTP 401/403 on `/users`. Leave as the placeholder to disable. |

Instead of editing the file you can pass tokens as parameters or set environment variables. See [Running the script](#running-the-script).

If the reseller or admin token is still `ENTER_YOUR_TOKEN_HERE` when you run the script, it stops with an error rather than sending a bad request.

### 2. Check the API URL

The default is the North America host:

```
https://na-saas-npp.backup.ninjarmm.com/api/
```

If your SaaS Backup account is in another region or environment, that host will not work and you will see a name-resolution error, a 404, or a 401. Use the host of the SaaS Backup console you sign in to, or ask NinjaOne support for your reseller API address. Keep the `/api/` path.

Quick test (should return `OK`):

```powershell
Invoke-RestMethod -Uri 'https://YOUR-HOST/api/status' -Headers @{ 'X-Reseller-Token' = 'YOUR_RESELLER_TOKEN' }
```

To change the address, either:

- pass it on the command line: `-BaseUrl 'https://YOUR-HOST/api/'`, or
- edit the default on the `[string]$BaseUrl` line in the param block.

The script prints the API address it is using when it starts.

### 3. Execution policy

If Windows reports that the script "is not digitally signed", run one of these:

```powershell
Unblock-File .\NinjaSaaSBackup-DailyReport-Template.ps1
```

or run it once with the policy bypassed for that process only:

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\NinjaSaaSBackup-DailyReport-Template.ps1
```

## Running the script

Open PowerShell in the folder containing the script.

**With tokens already entered in the file:**

```powershell
.\NinjaSaaSBackup-DailyReport-Template.ps1
```

**With tokens as parameters:**

```powershell
.\NinjaSaaSBackup-DailyReport-Template.ps1 `
    -ResellerToken 'YOUR_RESELLER_TOKEN' `
    -AdminToken    'YOUR_ADMIN_TOKEN'
```

**With environment variables** (they disappear when the window closes, and keep tokens out of command history):

```powershell
$env:NINJA_SAAS_RESELLER_TOKEN = 'YOUR_RESELLER_TOKEN'
$env:NINJA_SAAS_ADMIN_TOKEN    = 'YOUR_ADMIN_TOKEN'
.\NinjaSaaSBackup-DailyReport-Template.ps1
```

**More examples:**

```powershell
# Save files outside OneDrive
.\NinjaSaaSBackup-DailyReport-Template.ps1 -OutputDir 'C:\Reports\NinjaSaaS'

# Only organizations whose email starts with "ron", flag anything older than 24 hours
.\NinjaSaaSBackup-DailyReport-Template.ps1 -OrgFilter 'ron*' -StaleHours 24

# Only check email and OneDrive
.\NinjaSaaSBackup-DailyReport-Template.ps1 -Services Email,OneDrive

# Save raw API responses (tokens redacted) for troubleshooting
.\NinjaSaaSBackup-DailyReport-Template.ps1 -SaveRaw
```

Progress is printed to the console, followed by a one-line summary and the paths of the HTML and CSV files.

## Parameters

| Parameter | Default | Description |
|---|---|---|
| `-BaseUrl` | `https://na-saas-npp.backup.ninjarmm.com/api/` | API address. Change for other regions or environments. |
| `-ResellerToken` | `ENTER_YOUR_TOKEN_HERE` (or env `NINJA_SAAS_RESELLER_TOKEN`) | Reseller token (`X-Reseller-Token`). |
| `-AdminToken` | `ENTER_YOUR_TOKEN_HERE` (or env `NINJA_SAAS_ADMIN_TOKEN`) | Reseller admin token used to list organizations. |
| `-AltAdminToken` | `ENTER_YOUR_TOKEN_HERE` (disabled) | Optional fallback admin token if `-AdminToken` gets 401/403 on `/users`. |
| `-Services` | all eight | Which services to check: `Email`, `OneDrive`, `Calendar`, `Contact`, `Task`, `SharePoint`, `SharedDrive`, `Teams`. |
| `-StaleHours` | `36` | Hours without a completed backup before an item is Stale. |
| `-OrgFilter` | none | Wildcard on the organization email, for example `'ron*'`. |
| `-OutputDir` | `NinjaSaaSBackupReports` next to the script | Where the HTML, CSV and raw files are written. |
| `-SaveRaw` | off | Saves the first raw response of each endpoint (tokens redacted) to `OutputDir\raw`. |
| `-SmtpServer` | none | SMTP server. Setting it with `-MailFrom` and `-MailTo` turns on email. |
| `-SmtpPort` | `587` | SMTP port (SSL is always used). |
| `-MailFrom` | none | Sender address. |
| `-MailTo` | none | One or more recipient addresses. |
| `-SmtpCredential` | none | `PSCredential` for the SMTP server, for example `(Get-Credential)`. |
| `-FailOnIssues` | off | Exit with code `1` if any item is Failed or Stale. |

## Output

Files are written to the output folder with today's date:

| File | Contents |
|---|---|
| `NinjaSaaSBackup_Daily_yyyy-MM-dd.html` | The report: totals, a "needs attention" table, summaries by organization and by service, and any collection problems. |
| `NinjaSaaSBackup_Daily_yyyy-MM-dd.csv` | Every item checked. |
| `raw\*.json` | Only with `-SaveRaw`. Redacted API responses for troubleshooting. |

Running again on the same day overwrites that day's HTML and CSV.

### The HTML report

- Total tiles: total items, successful, failed, stale, running, no backup yet.
- **Needs attention:** every Failed, Stale and NoBackupYet item with its error text, sorted worst first.
- **By organization** and **By service** summary tables.
- **Collection problems:** API calls that failed (for example a 401 or 500) so a gap in the data is visible instead of silent.
- **Light/dark toggle** in the top-right corner. It starts from your system setting and remembers your choice in the browser. The button is hidden when printing.

### CSV columns

`Organization`, `Service`, `Item`, `Parent`, `Result`, `BackupStatus`, `LastBackupUtc`, `HoursSince`, `Errors`

`Parent` is the domain for SharePoint sites, shared drives and teams. `Errors` is truncated to 300 characters.

## How items are classified

Checked in this order; the first match wins.

| Result | Rule |
|---|---|
| **Deactivated** | The item has a `deactivated_since` value. |
| **Failed** | The item has error text, or its backup status contains "fail" or "error". |
| **Running** | No completed backup yet and the status contains "run", "prepar", "queue" or "progress". |
| **NoBackupYet** | No `last_backup` value and no running status. |
| **Stale** | Last backup is older than `-StaleHours`. |
| **Running** | Recent backup, but the status says it is running/preparing/queued. |
| **Success** | Everything else. |

The API document does not list the possible `backup_status` values. If your CSV shows status words that are classified wrongly, adjust the `Get-BackupResult` function.

## Scheduling a daily run

Task Scheduler or a NinjaOne scheduled script can run it with:

```
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "C:\Scripts\NinjaSaaSBackup-DailyReport-Template.ps1" -OutputDir "C:\Reports\NinjaSaaS" -FailOnIssues
```

Use `-FailOnIssues` if the scheduler should treat a failed or stale backup as a failed run (exit code 1).

## Emailing the report

Add the SMTP parameters:

```powershell
.\NinjaSaaSBackup-DailyReport-Template.ps1 `
    -SmtpServer smtp.example.com -SmtpPort 587 `
    -MailFrom backups@example.com -MailTo you@example.com,team@example.com `
    -SmtpCredential (Get-Credential)
```

The subject line summarizes the result, for example `NinjaOne SaaS Backup 2026-12-03 - 2 failed, 1 stale, 120 OK`. The email body is a light-only version of the report (mail clients ignore scripts and CSS variables), with the CSV attached.

The script uses `Send-MailMessage`, which Microsoft marks as obsolete. It still works in Windows PowerShell 5.1 and PowerShell 7, but if your mail provider requires modern authentication you may need a different delivery method.

## Troubleshooting

### Script is not digitally signed
See [Execution policy](#3-execution-policy).

### "Set your tokens" error on start
`-ResellerToken` or `-AdminToken` is still `ENTER_YOUR_TOKEN_HERE`. Edit the param block, pass the parameters, or set the environment variables.

### Warning: `/users returned HTTP 401 with the primary admin token`
The admin token was rejected. If `-AltAdminToken` is set, the script retries with it. If both fail, check that you are using the reseller admin token and the correct reseller token for this environment.

### "Could not reach a valid API" or name-resolution error
The API address is wrong for your region or environment. See [Check the API URL](#2-check-the-api-url).

### Items show blank names or "NoBackupYet" for everything
The response shape was not what the script expected. Re-run with `-SaveRaw` and inspect the files in the `raw` folder (tokens are redacted, but they contain customer email addresses). The script reads plain arrays, `{data, pagination}` and `{result_set, pagination, api_version}` responses.

### A service says "not available for this organization (404), skipped"
Normal. For example, a Google tenant has no SharePoint. 404s are skipped and not reported as problems.

### Items listed under "Collection problems"
These are API calls that failed (401, 403, 500, timeout). The affected organization and service are listed. Those items are missing from the report, so treat the counts for that organization as incomplete.

### The same organization appears twice
`/users` can return duplicates. The script keeps one entry per token. If two different organizations share an email address, the second is labelled `email [org ID]`.

### CSV warning about `NoTypeInformation`
Handled. The script only passes that option on Windows PowerShell 5.1.

## API endpoints used

All requests are `GET`, with the headers `X-Reseller-Token` and `X-Access-Token`. `GET /users` uses the reseller admin token. Everything else uses each organization's own authentication token returned by `/users`.

- `/users`
- `/accounts`, `/onedrives`, `/calendars`, `/contacts`, `/tasks`
- `/sharepoints/domains` and `/sharepoints/domains/{id}/sites`
- `/shareddrives/domains` and `/shareddrives/domains/{id}/drives`
- `/teams_and_groups/domains` and `/teams_and_groups/domains/{id}/teams`

Paging: the script follows `pagination.total_pages` where the response has it, otherwise keeps requesting `page=N` until a page returns fewer than 25 items or repeats the previous page. Transient errors are retried up to three times; 400, 401, 403 and 404 are not retried.

## Security notes

- The reseller admin token can read backup data for every customer. Treat it like a password.
- Do not leave real tokens in a shared copy of the script. Use environment variables or a secrets vault for scheduled runs.
- Tokens are never written to the HTML, the CSV or the saved raw files. The raw files redact `authentication_token`, `reseller_token`, `api_token` and `password` fields.
- The report and CSV list your customers' organizations and accounts. Store them in a restricted folder, and consider `-OutputDir` outside OneDrive or other synced folders.
- Rotate any token that has been pasted into a chat, ticket or shared document.

## Known limitations

- Possible `backup_status` values are not documented by the API, so classification relies on error text, last backup time and keyword matching.
- Journal (`/journals`, `/ndr_journals`), Google Drive (`/googledrives`), connection failures and deactivated/deleted account endpoints are not included.
- Email delivery uses `Send-MailMessage`, which is obsolete.
- The script has not been verified against every account type. If a result looks wrong, run with `-SaveRaw` and compare the raw JSON with the CSV.
