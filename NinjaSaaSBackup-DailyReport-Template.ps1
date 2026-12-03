<#
.SYNOPSIS
  Daily success/failure report for NinjaOne SaaS Backup (reseller REST API v1.0.0).

.DESCRIPTION
  Pulls every organization from the reseller API, checks the backup status of each item
  (Email, OneDrive, Calendar, Contact, Task, SharePoint sites, Shared Drives, Teams/Groups),
  and writes a dated HTML report (light/dark toggle) and a CSV. Can also email them.

  Result per item:
    Success      last backup is recent and there are no errors
    Failed       the item reports an error, or its status says fail/error
    Stale        last backup is older than -StaleHours (default 36)
    Running      backup is queued, preparing or in progress
    NoBackupYet  no backup has completed yet
    Deactivated  the item is deactivated
  Tokens are never written to the report or the CSV.

  HOW TO USE
  1. Replace each ENTER_YOUR_TOKEN_HERE in the param block (or pass -ResellerToken / -AdminToken, or set the NINJA_SAAS_RESELLER_TOKEN / NINJA_SAAS_ADMIN_TOKEN environment variables). Reseller Token goes on the ResellerToken line, your Authentication Token on the AdminToken line. The AltAdminToken (Secret Token) line is optional.
  2. CHECK THE API URL. The default is the North America host:
         https://na-saas-npp.backup.ninjarmm.com/api/
     If your SaaS Backup account is in another region or environment, that host will not work
     (you will see a name-resolution error, 404, or 401). Use the host of the SaaS Backup console
     you sign in to, or ask NinjaOne support for your reseller API address, and keep the /api/ path.
     To check an address quickly (should return OK; use your own reseller token):
       Invoke-RestMethod -Uri 'https://YOUR-HOST/api/status' -Headers @{'X-Reseller-Token'='YOUR_RESELLER_TOKEN'}
     To change it, EITHER pass it on the command line:
       .\NinjaSaaSBackup-DailyReport-Template.ps1 -BaseUrl 'https://YOUR-HOST/api/'
     OR edit the default on the [string]$BaseUrl line in the param block of this file.
  3. Open PowerShell (5.1 or 7) in the folder that holds this file.
  4. If Windows says the script is "not digitally signed", run ONE of these first:
       Unblock-File .\NinjaSaaSBackup-DailyReport-Template.ps1
       powershell.exe -ExecutionPolicy Bypass -File .\NinjaSaaSBackup-DailyReport-Template.ps1      (one-off, changes nothing)
  5. Run it (examples below). Progress prints to the console.
  6. Open the HTML report from the NinjaSaaSBackupReports folder created next to the script
     (or from -OutputDir). The CSV with every item is saved beside it. Files are named
     NinjaSaaSBackup_Daily_yyyy-MM-dd.html / .csv.
  7. Use the Light/Dark button in the report's top-right corner to switch themes.
  8. First run or odd results (blank names, unexpected statuses)? Add -SaveRaw and check the
     'raw' folder under the output folder. Responses there have tokens redacted.

  TO RUN EVERY DAY
  Schedule it with Task Scheduler or a NinjaOne scheduled script, for example:
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "C:\Scripts\NinjaSaaSBackup-DailyReport-Template.ps1" -FailOnIssues
  -FailOnIssues makes the script exit with code 1 when anything is failed or stale.

.PARAMETER BaseUrl
  API address. Default: https://na-saas-npp.backup.ninjarmm.com/api/ (North America).
  Change it if your account is hosted in another region or environment.
.PARAMETER ResellerToken
  Reseller token (X-Reseller-Token). Env var override: NINJA_SAAS_RESELLER_TOKEN
.PARAMETER AdminToken
  Reseller admin token used to list organizations (GET /users). Env var override: NINJA_SAAS_ADMIN_TOKEN
.PARAMETER AltAdminToken
  Optional second token tried if the AdminToken gets HTTP 401/403 on /users.
.PARAMETER Services
  Which services to check. Default: Email, OneDrive, Calendar, Contact, Task, SharePoint, SharedDrive, Teams
.PARAMETER StaleHours
  Hours without a completed backup before an item is Stale. Default 36.
.PARAMETER OrgFilter
  Wildcard on the organization email, for example 'ron*'. Default: all organizations.
.PARAMETER OutputDir
  Where the HTML, CSV and raw files go. Default: NinjaSaaSBackupReports next to the script.
.PARAMETER SaveRaw
  Save the first raw response of each endpoint (tokens redacted) for troubleshooting.
.PARAMETER SmtpServer
  Email the report. Also needs -MailFrom and -MailTo; optional -SmtpPort (587) and -SmtpCredential.
  The emailed copy is always light-themed, with the CSV attached.
.PARAMETER FailOnIssues
  Exit with code 1 when any item is Failed or Stale.

.EXAMPLE
  .\NinjaSaaSBackup-DailyReport-Template.ps1
  Runs with the tokens set in the param block or in the environment variables.

.EXAMPLE
  .\NinjaSaaSBackup-DailyReport-Template.ps1 -ResellerToken 'xxxx' -AdminToken 'yyyy' -OutputDir 'C:\Reports\NinjaSaaS'
  Passes tokens on the command line and saves the files outside OneDrive.

.EXAMPLE
  .\NinjaSaaSBackup-DailyReport-Template.ps1 -OrgFilter 'ron*' -StaleHours 24 -SaveRaw
  Checks only matching organizations, flags anything older than 24 hours, saves raw responses.

.EXAMPLE
  .\NinjaSaaSBackup-DailyReport-Template.ps1 -SmtpServer smtp.example.com -MailFrom backups@example.com -MailTo you@example.com -SmtpCredential (Get-Credential)
  Emails the report.

.NOTES
  The API document does not list the possible backup_status values. If the CSV shows status
  words that are not classified correctly, adjust Get-BackupResult.
#>
[CmdletBinding()]
param(
    [string]$BaseUrl       = 'https://na-saas-npp.backup.ninjarmm.com/api/',
    # Credentials are built in so the script runs with no arguments. Environment variables or
    # parameters override them. Anyone who can read this file can use these tokens.
    [string]$ResellerToken = $(if ($env:NINJA_SAAS_RESELLER_TOKEN) { $env:NINJA_SAAS_RESELLER_TOKEN } else { 'ENTER_YOUR_TOKEN_HERE' }),
    [string]$AdminToken    = $(if ($env:NINJA_SAAS_ADMIN_TOKEN)    { $env:NINJA_SAAS_ADMIN_TOKEN }    else { 'ENTER_YOUR_TOKEN_HERE' }),   # "Authentication Token" - confirmed to work for /users
    [string]$AltAdminToken = 'ENTER_YOUR_TOKEN_HERE',                                                                                   # "Secret Token" - got 401 on /users, kept only as a fallback
    [switch]$SaveRaw,   # save the first raw response of each endpoint (tokens redacted) to OutputDir\raw for troubleshooting
    [string[]]$Services    = @('Email','OneDrive','Calendar','Contact','Task','SharePoint','SharedDrive','Teams'),
    [int]$StaleHours       = 36,
    [string]$OrgFilter,
    [string]$OutputDir     = (Join-Path ($(if ($PSScriptRoot) { $PSScriptRoot } else { $env:TEMP })) 'NinjaSaaSBackupReports'),

    # Optional email delivery
    [string]$SmtpServer,
    [int]$SmtpPort = 587,
    [string]$MailFrom,
    [string[]]$MailTo,
    [pscredential]$SmtpCredential,

    # Return exit code 1 when anything failed/stale (handy for NinjaOne script result / monitoring)
    [switch]$FailOnIssues
)

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12

if (-not $ResellerToken -or -not $AdminToken -or $ResellerToken -eq 'ENTER_YOUR_TOKEN_HERE' -or $AdminToken -eq 'ENTER_YOUR_TOKEN_HERE') {
    throw 'Set your tokens: replace ENTER_YOUR_TOKEN_HERE in the param block, pass -ResellerToken / -AdminToken, or set NINJA_SAAS_RESELLER_TOKEN and NINJA_SAAS_ADMIN_TOKEN.'
}
if ($AltAdminToken -eq 'ENTER_YOUR_TOKEN_HERE') { $AltAdminToken = $null }
$script:Base = $BaseUrl.TrimEnd('/')
$script:Issues = New-Object System.Collections.Generic.List[string]   # collection problems (403, timeouts, ...)

# ---------------------------------------------------------------- API helpers
function Invoke-SaaSApi {
    param([string]$Path, [string]$AccessToken, [hashtable]$Query = @{})
    $qs = ($Query.GetEnumerator() | ForEach-Object { '{0}={1}' -f $_.Key, [uri]::EscapeDataString([string]$_.Value) }) -join '&'
    $uri = "$script:Base$Path"
    if ($qs) { $uri += "?$qs" }
    $headers = @{ 'X-Reseller-Token' = $ResellerToken; 'X-Access-Token' = $AccessToken; 'Accept' = 'application/json' }

    for ($i = 1; $i -le 3; $i++) {
        try {
            return Invoke-RestMethod -Uri $uri -Headers $headers -Method Get -TimeoutSec 60
        } catch {
            $code = $null
            if ($_.Exception.Response) { $code = [int]$_.Exception.Response.StatusCode }
            # 400/401/403/404 will not get better on retry
            if ($code -in 400, 401, 403, 404 -or $i -eq 3) { throw }
            Start-Sleep -Seconds (2 * $i)
        }
    }
}

# Older endpoints: 25 per page, ?page=N. Stops on a short/empty page, or if the API
# ignores "page" and keeps returning the same data.
function Get-AllPages {
    param([string]$Path, [string]$AccessToken, [hashtable]$Query = @{})
    $all = New-Object System.Collections.Generic.List[object]
    $page = 1
    $prevKey = $null
    do {
        $q = $Query.Clone(); $q['page'] = $page
        $r = Invoke-SaaSApi -Path $Path -AccessToken $AccessToken -Query $q
        if ($SaveRaw -and $page -eq 1) { Save-RawResponse -Path $Path -Response $r }

        # Responses come in three shapes: a plain array, {data, pagination}, or {result_set, pagination, api_version}
        $pg = $null
        if ($null -eq $r)                              { $items = @() }
        elseif ($r.PSObject.Properties['result_set'])  { $items = @($r.result_set); $pg = $r.pagination }
        elseif ($r.PSObject.Properties['data'])        { $items = @($r.data);       $pg = $r.pagination }
        else                                           { $items = @($r) }

        $key = ($items | ForEach-Object { $_.id }) -join ','
        if ($page -gt 1 -and $key -eq $prevKey) { break }
        $prevKey = $key

        foreach ($i in $items) { $all.Add($i) }

        if ($pg -and $pg.PSObject.Properties['total_pages']) {
            $more = $page -lt [int]$pg.total_pages
        } elseif ($pg -and $pg.PSObject.Properties['next_page']) {
            $more = $true
        } else {
            $more = $items.Count -ge 25
        }
        $page++
    } while ($more -and $items.Count -gt 0 -and $page -le 500)
    return $all
}

function Save-RawResponse {
    param([string]$Path, $Response)
    $dir = Join-Path $OutputDir 'raw'
    New-Item -ItemType Directory -Path $dir -Force | Out-Null
    $json = $Response | ConvertTo-Json -Depth 8
    # redact anything that looks like a token or secret
    $json = $json -replace '("(?:authentication_token|reseller_token|api_token|password)"\s*:\s*)"[^"]*"', '$1"REDACTED"'
    $name = ($Path.Trim('/') -replace '[^A-Za-z0-9]+', '_') + '.json'
    if (-not (Test-Path (Join-Path $dir $name))) { Set-Content -Path (Join-Path $dir $name) -Value $json -Encoding UTF8 }
}

# ---------------------------------------------------------------- classification
function ConvertTo-Utc($v) {
    if ($null -eq $v -or "$v" -eq '') { return $null }
    if ($v -is [datetime]) { return $v.ToUniversalTime() }
    try { return [datetimeoffset]::Parse([string]$v, [Globalization.CultureInfo]::InvariantCulture).UtcDateTime } catch { return $null }
}

function Get-ErrorText($e) {
    if ($null -eq $e) { return '' }
    if ($e -is [string]) { return $e.Trim() }
    $t = ($e | ConvertTo-Json -Compress -Depth 5)
    if ($t -in '{}', '[]', 'null') { return '' }
    return $t
}

function Get-BackupResult {
    param($Status, $LastBackupUtc, $ErrorText, $Deactivated)
    if ($Deactivated)                          { return 'Deactivated' }
    if ($ErrorText)                            { return 'Failed' }
    if ("$Status" -match 'fail|error')         { return 'Failed' }
    if (-not $LastBackupUtc) {
        if ("$Status" -match 'run|prepar|queue|progress') { return 'Running' }
        return 'NoBackupYet'
    }
    if ($LastBackupUtc -lt (Get-Date).ToUniversalTime().AddHours(-$StaleHours)) { return 'Stale' }
    if ("$Status" -match 'run|prepar|queue|progress')     { return 'Running' }
    return 'Success'
}

function New-Row {
    param($Org, $Service, $Name, $Parent, $Item)
    $last = ConvertTo-Utc $Item.last_backup
    $err  = Get-ErrorText $Item.errors
    $stat = $Item.current_backup_status
    [pscustomobject]@{
        Organization  = $Org
        Service       = $Service
        Item          = $Name
        Parent        = $Parent
        Result        = Get-BackupResult -Status $stat -LastBackupUtc $last -ErrorText $err -Deactivated $Item.deactivated_since
        BackupStatus  = $stat
        LastBackupUtc = if ($last) { $last.ToString('yyyy-MM-dd HH:mm') } else { '' }
        HoursSince    = if ($last) { [math]::Round(((Get-Date).ToUniversalTime() - $last).TotalHours, 1) } else { $null }
        Errors        = if ($err.Length -gt 300) { $err.Substring(0, 300) + '...' } else { $err }
    }
}

# ---------------------------------------------------------------- collection
$simple = @{
    Email    = @{ Path = '/accounts';   Name = 'email' }
    OneDrive = @{ Path = '/onedrives';  Name = 'email' }
    Calendar = @{ Path = '/calendars';  Name = 'email' }
    Contact  = @{ Path = '/contacts';   Name = 'email' }
    Task     = @{ Path = '/tasks';      Name = 'email' }
}
$nested = @{
    SharePoint  = @{ Parent = '/sharepoints/domains';          ParentName = 'domain_name'; Child = '/sharepoints/domains/{0}/sites';        Name = 'sp_site' }
    SharedDrive = @{ Parent = '/shareddrives/domains';         ParentName = 'sd_domain';   Child = '/shareddrives/domains/{0}/drives';      Name = 'sd_drive' }
    Teams       = @{ Parent = '/teams_and_groups/domains';     ParentName = 'domain_name'; Child = '/teams_and_groups/domains/{0}/teams';   Name = 'group_name' }
}

Write-Host "API address: $script:Base"
Write-Host 'Fetching organizations...'
try {
    $allUsers = Invoke-SaaSApi -Path '/users' -AccessToken $AdminToken
} catch {
    $code = if ($_.Exception.Response) { [int]$_.Exception.Response.StatusCode } else { 0 }
    if ($code -in 401, 403 -and $AltAdminToken) {
        Write-Warning "/users returned HTTP $code with the primary admin token; trying the alternate token."
        $allUsers = Invoke-SaaSApi -Path '/users' -AccessToken $AltAdminToken
    } else {
        if ($code -in 0, 404) { Write-Warning "Could not reach a valid API at $script:Base - check the API URL (-BaseUrl) for your region/environment." }
        throw
    }
}
if ($allUsers -and $allUsers.PSObject.Properties['result_set']) { $allUsers = $allUsers.result_set }
elseif ($allUsers -and $allUsers.PSObject.Properties['data'])   { $allUsers = $allUsers.data }
# /users can list the same organization more than once; keep one entry per token
$orgs = @($allUsers) | Where-Object { $_.authentication_token -and -not $_.customer_deactivated } |
        Sort-Object authentication_token -Unique
$dupNames = @($orgs | Group-Object email | Where-Object Count -gt 1 | ForEach-Object Name)
foreach ($o in $orgs) {
    $label = if ($o.email -in $dupNames) { "$($o.email) [org $($o.organization_id)]" } else { $o.email }
    $o | Add-Member -NotePropertyName DisplayName -NotePropertyValue $label -Force
}
if ($OrgFilter) { $orgs = $orgs | Where-Object { $_.email -like $OrgFilter } }
Write-Host ("{0} organization(s) to check" -f @($orgs).Count)

$rows = New-Object System.Collections.Generic.List[object]

foreach ($org in $orgs) {
    $orgName = $org.DisplayName
    $tok = $org.authentication_token
    Write-Host "  $orgName"

    foreach ($svc in $Services) {
        try {
            if ($simple.ContainsKey($svc)) {
                $cfg = $simple[$svc]
                foreach ($it in (Get-AllPages -Path $cfg.Path -AccessToken $tok)) {
                    $rows.Add((New-Row -Org $orgName -Service $svc -Name $it.($cfg.Name) -Parent '' -Item $it))
                }
            }
            elseif ($nested.ContainsKey($svc)) {
                $cfg = $nested[$svc]
                foreach ($dom in (Get-AllPages -Path $cfg.Parent -AccessToken $tok)) {
                    $childPath = $cfg.Child -f $dom.id
                    foreach ($it in (Get-AllPages -Path $childPath -AccessToken $tok)) {
                        $rows.Add((New-Row -Org $orgName -Service $svc -Name $it.($cfg.Name) -Parent $dom.($cfg.ParentName) -Item $it))
                    }
                }
            }
            else { $script:Issues.Add("Unknown service '$svc'") }
        } catch {
            $code = if ($_.Exception.Response) { [int]$_.Exception.Response.StatusCode } else { 'n/a' }
            # 404 = this organization has no such service (e.g. SharePoint on a Google tenant); not a problem
            if ($code -eq 404) { Write-Host "    $svc : not available for this organization (404), skipped" }
            else { $script:Issues.Add("$orgName / $svc : HTTP $code - $($_.Exception.Message)") }
        }
    }
}

# ---------------------------------------------------------------- summarize
$order     = 'Failed', 'Stale', 'NoBackupYet', 'Running', 'Success', 'Deactivated'
$attention = @($rows | Where-Object { $_.Result -in 'Failed', 'Stale', 'NoBackupYet' } |
               Sort-Object @{e = { [array]::IndexOf($order, $_.Result) } }, Organization, Service, Item)

$total   = $rows.Count
$counts  = @{}
foreach ($r in $order) { $counts[$r] = @($rows | Where-Object Result -eq $r).Count }

$orgSummary = $rows | Group-Object Organization | ForEach-Object {
    $g = $_.Group
    [pscustomobject]@{
        Organization = $_.Name
        Total        = $g.Count
        Success      = @($g | Where-Object Result -eq 'Success').Count
        Failed       = @($g | Where-Object Result -eq 'Failed').Count
        Stale        = @($g | Where-Object Result -eq 'Stale').Count
        Running      = @($g | Where-Object Result -eq 'Running').Count
        NoBackupYet  = @($g | Where-Object Result -eq 'NoBackupYet').Count
    }
} | Sort-Object @{e = { $_.Failed + $_.Stale } } -Descending

$svcSummary = $rows | Group-Object Service | ForEach-Object {
    $g = $_.Group
    [pscustomobject]@{
        Service = $_.Name
        Total   = $g.Count
        Success = @($g | Where-Object Result -eq 'Success').Count
        Failed  = @($g | Where-Object Result -eq 'Failed').Count
        Stale   = @($g | Where-Object Result -eq 'Stale').Count
    }
}

# ---------------------------------------------------------------- output files
New-Item -ItemType Directory -Path $OutputDir -Force | Out-Null
$stamp   = Get-Date -Format 'yyyy-MM-dd'
$csvPath = Join-Path $OutputDir "NinjaSaaSBackup_Daily_$stamp.csv"
$htmPath = Join-Path $OutputDir "NinjaSaaSBackup_Daily_$stamp.html"
$sorted = $rows | Sort-Object Organization, Service, Item
if ($PSVersionTable.PSVersion.Major -ge 6) { $sorted | Export-Csv -Path $csvPath -Encoding UTF8 }
else { $sorted | Export-Csv -Path $csvPath -NoTypeInformation -Encoding UTF8 }

function ConvertTo-HtmlSafe($s) { [System.Net.WebUtility]::HtmlEncode([string]$s) }

function ConvertTo-HtmlTable($data, $columns) {
    if (-not $data -or @($data).Count -eq 0) { return '<p class="muted">None</p>' }
    $sb = New-Object System.Text.StringBuilder
    [void]$sb.Append('<table><thead><tr>')
    foreach ($c in $columns) { [void]$sb.Append("<th>$(ConvertTo-HtmlSafe $c)</th>") }
    [void]$sb.Append('</tr></thead><tbody>')
    foreach ($d in $data) {
        [void]$sb.Append('<tr>')
        foreach ($c in $columns) {
            $v = $d.$c
            if ($c -eq 'Result') { [void]$sb.Append("<td><span class='pill $(ConvertTo-HtmlSafe $v)'>$(ConvertTo-HtmlSafe $v)</span></td>") }
            else                 { [void]$sb.Append("<td>$(ConvertTo-HtmlSafe $v)</td>") }
        }
        [void]$sb.Append('</tr>')
    }
    [void]$sb.Append('</tbody></table>')
    $sb.ToString()
}

$issueHtml = if ($script:Issues.Count) {
    '<h2>Collection problems</h2><ul>' + (($script:Issues | ForEach-Object { "<li>$(ConvertTo-HtmlSafe $_)</li>" }) -join '') + '</ul>'
} else { '' }

# ---- report HTML: layout CSS shared by both versions
$cssBase = @'
 body{font-family:Segoe UI,Arial,sans-serif;margin:24px}
 h1{margin-bottom:0}
 .kpis{display:flex;gap:12px;flex-wrap:wrap;margin:16px 0}
 .kpi{border-radius:8px;padding:12px 18px;min-width:110px}
 .kpi b{font-size:26px;display:block}
 table{border-collapse:collapse;width:100%;margin:8px 0 24px;font-size:13px}
 th,td{padding:6px 8px;text-align:left;vertical-align:top}
 .pill{padding:2px 8px;border-radius:10px;font-size:12px;font-weight:600;white-space:nowrap}
'@

# ---- file version: light/dark themes driven by CSS variables, with a toggle button
$cssThemed = @'
 :root{color-scheme:light;--bg:#ffffff;--fg:#1f2933;--muted:#6b7280;--border:#e5e7eb;--th:#f3f4f6;--row:#f9fafb;--kpi:#f3f4f6;
  --ok-bg:#dcfce7;--ok-fg:#166534;--fail-bg:#fee2e2;--fail-fg:#991b1b;--stale-bg:#ffedd5;--stale-fg:#9a3412;
  --none-bg:#fef9c3;--none-fg:#854d0e;--run-bg:#dbeafe;--run-fg:#1e40af;--off-bg:#e5e7eb;--off-fg:#374151;
  --btn-bg:#ffffff;--btn-fg:#1f2933;--btn-border:#cbd5e1}
 :root[data-theme=dark]{color-scheme:dark;--bg:#0f172a;--fg:#e2e8f0;--muted:#94a3b8;--border:#334155;--th:#1e293b;--row:#131c31;--kpi:#1e293b;
  --ok-bg:#14532d;--ok-fg:#bbf7d0;--fail-bg:#7f1d1d;--fail-fg:#fecaca;--stale-bg:#7c2d12;--stale-fg:#fed7aa;
  --none-bg:#713f12;--none-fg:#fde68a;--run-bg:#1e3a8a;--run-fg:#bfdbfe;--off-bg:#334155;--off-fg:#cbd5e1;
  --btn-bg:#1e293b;--btn-fg:#e2e8f0;--btn-border:#475569}
 body{background:var(--bg);color:var(--fg)}
 .muted{color:var(--muted)}
 .kpi{background:var(--kpi)}
 .kpi.Success{background:var(--ok-bg);color:var(--ok-fg)}.kpi.Failed{background:var(--fail-bg);color:var(--fail-fg)}
 .kpi.Stale{background:var(--stale-bg);color:var(--stale-fg)}.kpi.Running{background:var(--run-bg);color:var(--run-fg)}
 .kpi.NoBackupYet{background:var(--none-bg);color:var(--none-fg)}
 th,td{border:1px solid var(--border)}
 th{background:var(--th)}
 tbody tr:nth-child(even){background:var(--row)}
 .pill.Success{background:var(--ok-bg);color:var(--ok-fg)}.pill.Failed{background:var(--fail-bg);color:var(--fail-fg)}
 .pill.Stale{background:var(--stale-bg);color:var(--stale-fg)}.pill.NoBackupYet{background:var(--none-bg);color:var(--none-fg)}
 .pill.Running{background:var(--run-bg);color:var(--run-fg)}.pill.Deactivated{background:var(--off-bg);color:var(--off-fg)}
 #themeToggle{position:fixed;top:14px;right:16px;padding:6px 12px;border-radius:16px;border:1px solid var(--btn-border);
  background:var(--btn-bg);color:var(--btn-fg);font:600 13px Segoe UI,Arial,sans-serif;cursor:pointer}
 #themeToggle:focus-visible{outline:2px solid #3b82f6;outline-offset:2px}
 @media print{#themeToggle{display:none}}
'@

$toggleHtml = '<button id="themeToggle" type="button" aria-label="Toggle light and dark mode">Dark mode</button>'

# ASCII-only on purpose (Windows PowerShell 5.1 reads BOM-less files as ANSI)
$themeJs = @'
(function(){
 var r=document.documentElement,b=document.getElementById('themeToggle'),t=null;
 try{t=localStorage.getItem('ninja-report-theme');}catch(e){}
 if(t!=='dark'&&t!=='light'){t=(window.matchMedia&&matchMedia('(prefers-color-scheme: dark)').matches)?'dark':'light';}
 function apply(x){r.setAttribute('data-theme',x);b.textContent=(x==='dark')?'\u2600 Light mode':'\u263E Dark mode';b.setAttribute('aria-pressed',x==='dark'?'true':'false');}
 apply(t);
 b.addEventListener('click',function(){t=(t==='dark')?'light':'dark';apply(t);try{localStorage.setItem('ninja-report-theme',t);}catch(e){}});
})();
'@

# ---- email version: fixed light colors (mail clients drop scripts and CSS variables)
$cssLight = @'
 body{color:#1f2933;background:#ffffff}
 .muted{color:#6b7280}
 .kpi{background:#f3f4f6}
 .kpi.Success{background:#dcfce7}.kpi.Failed{background:#fee2e2}.kpi.Stale{background:#ffedd5}.kpi.Running{background:#dbeafe}.kpi.NoBackupYet{background:#fef9c3}
 th,td{border:1px solid #e5e7eb}
 th{background:#f3f4f6}
 .pill.Success{background:#dcfce7;color:#166534}.pill.Failed{background:#fee2e2;color:#991b1b}
 .pill.Stale{background:#ffedd5;color:#9a3412}.pill.NoBackupYet{background:#fef9c3;color:#854d0e}
 .pill.Running{background:#dbeafe;color:#1e40af}.pill.Deactivated{background:#e5e7eb;color:#374151}
'@

$head = @"
<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>NinjaOne SaaS Backup - Daily Report $stamp</title><style>
"@

$body = @"
<h1>NinjaOne SaaS Backup - Daily Report</h1>
<div class="muted">Generated $(Get-Date -Format 'yyyy-MM-dd HH:mm zzz') &middot; $(@($orgs).Count) organizations &middot; stale = no completed backup in $StaleHours h</div>
<div class="kpis">
 <div class="kpi"><b>$total</b>Total items</div>
 <div class="kpi Success"><b>$($counts['Success'])</b>Successful</div>
 <div class="kpi Failed"><b>$($counts['Failed'])</b>Failed</div>
 <div class="kpi Stale"><b>$($counts['Stale'])</b>Stale</div>
 <div class="kpi Running"><b>$($counts['Running'])</b>Running</div>
 <div class="kpi NoBackupYet"><b>$($counts['NoBackupYet'])</b>No backup yet</div>
</div>
<h2>Needs attention ($($attention.Count))</h2>
$(ConvertTo-HtmlTable $attention @('Organization','Service','Item','Parent','Result','BackupStatus','LastBackupUtc','HoursSince','Errors'))
<h2>By organization</h2>
$(ConvertTo-HtmlTable $orgSummary @('Organization','Total','Success','Failed','Stale','Running','NoBackupYet'))
<h2>By service</h2>
$(ConvertTo-HtmlTable $svcSummary @('Service','Total','Success','Failed','Stale'))
$issueHtml
<p class="muted">Full item list: $(ConvertTo-HtmlSafe (Split-Path $csvPath -Leaf))</p>
"@

$html      = $head + $cssBase + $cssThemed + '</style></head><body>' + $toggleHtml + $body + '<script>' + $themeJs + '</script></body></html>'
$htmlEmail = $head + $cssBase + $cssLight  + '</style></head><body>' + $body + '</body></html>'
Set-Content -Path $htmPath -Value $html -Encoding UTF8

# ---------------------------------------------------------------- optional email
if ($SmtpServer -and $MailFrom -and $MailTo) {
    $subject = "NinjaOne SaaS Backup $stamp - $($counts['Failed']) failed, $($counts['Stale']) stale, $($counts['Success']) OK"
    $mail = @{
        SmtpServer = $SmtpServer; Port = $SmtpPort; UseSsl = $true
        From = $MailFrom; To = $MailTo; Subject = $subject
        Body = $htmlEmail; BodyAsHtml = $true; Attachments = @($csvPath)
    }
    if ($SmtpCredential) { $mail.Credential = $SmtpCredential }
    Send-MailMessage @mail
    Write-Host "Emailed report to $($MailTo -join ', ')"
}

Write-Host ''
Write-Host ("Success {0} | Failed {1} | Stale {2} | Running {3} | NoBackupYet {4} | Deactivated {5}" -f `
    $counts['Success'], $counts['Failed'], $counts['Stale'], $counts['Running'], $counts['NoBackupYet'], $counts['Deactivated'])
Write-Host "HTML: $htmPath"
Write-Host "CSV : $csvPath"
if ($script:Issues.Count) { Write-Warning "$($script:Issues.Count) collection problem(s) - see report." }

if ($FailOnIssues -and ($counts['Failed'] + $counts['Stale']) -gt 0) { exit 1 }
