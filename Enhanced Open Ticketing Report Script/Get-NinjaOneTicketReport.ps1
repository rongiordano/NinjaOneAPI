<#
.SYNOPSIS
    Builds a filterable HTML report of open NinjaOne tickets, summarised by board.

.DESCRIPTION
    Connects to the NinjaOne Public API with a client-credentials API client, reads every
    ticket board, collects the tickets on each board, and writes a self-contained HTML
    report: stat cards, one card per board, a searchable/sortable ticket table, and a
    status breakdown chart.

    By default every status is included except any status containing the word CLOSED
    (for example "Closed" or "Closed - No Response") and RESOLVED (see -ExcludeStatuses).
    New, Open, Waiting (any status starting with "Waiting") and Paused get their own
    counts; any other status, such as a custom one, is counted as "Other".

    A ticket that sits on several boards (for example "All tickets" and "Facilities")
    appears once in the table and counts toward every board it belongs to.

.NOTES
    ---------------------------------------------------------------------------
    QUICK START
    ---------------------------------------------------------------------------
    1. Create an API client in NinjaOne
         Administration > Apps > API > Client app IDs > Add
         - Application platform : API Services (machine-to-machine)
         - Allowed grant types  : Client Credentials
         - Scopes               : Monitoring and Management
       Copy the Client ID and Client Secret (the secret is shown only once).

    2. Find your instance host. It is the host you browse to when you log in:
         app.ninjarmm.com   (US)         eu.ninjarmm.com   (EU)
         ca.ninjarmm.com    (Canada)     oc.ninjarmm.com   (Oceania)
         us2.ninjarmm.com   (US2)        or your custom/vanity domain

    3. Open PowerShell (Windows PowerShell 5.1 or PowerShell 7+), go to the folder that
       holds this script, and run it (see the options below).

    4. The report opens in your browser and is saved as
         NinjaOne-TicketReport-<yyyy-MM-dd_HHmm>.html
       in the current folder (change it with -OutputPath).

    ---------------------------------------------------------------------------
    WAYS TO RUN IT
    ---------------------------------------------------------------------------
    A. Prompt for the secret (recommended; nothing lands in shell history):
         .\Get-NinjaOneTicketReport.ps1 -Instance app.ninjarmm.com -ClientId "YOUR_ID" `
             -ClientSecret (Read-Host "Client secret" -AsSecureString)

    B. Fully interactive (the script asks for any value you leave out):
         .\Get-NinjaOneTicketReport.ps1

    C. Environment variables (handy for scheduled tasks and CI):
         $env:NINJA_INSTANCE      = "app.ninjarmm.com"
         $env:NINJA_CLIENT_ID     = "YOUR_ID"
         $env:NINJA_CLIENT_SECRET = "YOUR_SECRET"
         .\Get-NinjaOneTicketReport.ps1 -NoOpen

    D. Inline secret (works, but the secret stays in your shell history):
         .\Get-NinjaOneTicketReport.ps1 -Instance app.ninjarmm.com -ClientId "YOUR_ID" -ClientSecret "YOUR_SECRET"

    If PowerShell refuses to run the script (execution policy):
         Set-ExecutionPolicy -Scope Process Bypass        # this window only
         Unblock-File .\Get-NinjaOneTicketReport.ps1       # if it was downloaded

    ---------------------------------------------------------------------------
    HOW THE NUMBERS ARE BUILT
    ---------------------------------------------------------------------------
    - Tickets are found only by running boards, so a ticket that matches no board is
      not seen. Boards are saved filters, so a board such as "Unassigned tickets" only
      returns the tickets that match it.
    - "My tickets" is tied to the logged-in technician. An API client has no technician
      identity, so it is always empty and is skipped by default (-ExcludeBoards).
    - Only boards the API client is allowed to see are returned.
    - Total Tickets counts each ticket once, however many boards it is on.

    ---------------------------------------------------------------------------
    TROUBLESHOOTING
    ---------------------------------------------------------------------------
    "Authentication failed"
        Wrong region/host, client ID or secret, or the client lacks the Client
        Credentials grant or the Monitoring/Management scopes.

    "No boards returned"
        The API client does not have access to ticketing. Check its permissions.

    A board you can see in NinjaOne is missing from "Found N board(s)"
        The API client cannot see it (visibility or permissions), or it is listed in
        -ExcludeBoards. Run with -DumpRaw and check boards.json.

    A board card shows 0 but tickets exist
        Look at the "statuses:" line printed for that board, then the "Skipped" line.
        If the tickets are closed-type they are excluded on purpose; add or remove names
        with -ExcludeStatuses. Run with -DumpRaw to inspect exactly what the API returned.

    The run is slow
        Use -SkipLastComment. Without it the script makes one extra API call per ticket
        to find the last comment time.

    Garbled characters in the report
        The script and report are plain ASCII/UTF-8 and should display correctly; if you
        edit the script, save it as UTF-8.

    ---------------------------------------------------------------------------
    SECURITY
    ---------------------------------------------------------------------------
    - Treat the client secret like a password. Prefer option A or a secret vault
      (for example the SecretManagement module) over typing it inline.
    - The script is read-only against NinjaOne: it only reads boards, tickets and
      users. The one POST is the board "run" query, which does not change anything.
    - The HTML report and any -DumpRaw folder contain ticket data; store and share
      them accordingly. The report loads two Google Fonts files from the internet and
      falls back to system fonts when offline.

    Endpoints used:
      POST /ws/oauth/token                        - authentication
      GET  /v2/ticketing/trigger/boards           - list boards
      POST /v2/ticketing/trigger/board/{id}/run   - tickets on a board (cursor paged)
      GET  /v2/user/technicians                   - technician names for assignees
      GET  /v2/ticketing/ticket/{id}              - only if the board response has no assignee field
      GET  /v2/ticketing/ticket/{id}/log-entry    - last comment time (skip with -SkipLastComment)

.PARAMETER Instance
    Your NinjaOne host, e.g. app.ninjarmm.com, eu.ninjarmm.com, ca.ninjarmm.com,
    oc.ninjarmm.com, us2.ninjarmm.com or a custom domain. A leading https:// is ignored.
    Defaults to the NINJA_INSTANCE environment variable; prompted for if missing.

.PARAMETER ClientId
    API client ID. Defaults to the NINJA_CLIENT_ID environment variable; prompted for if
    missing.

.PARAMETER ClientSecret
    API client secret, as a SecureString or plain string. Defaults to the
    NINJA_CLIENT_SECRET environment variable; if neither is present you are prompted
    securely.

.PARAMETER Scope
    OAuth scope(s) to request. Default: "monitoring management".

.PARAMETER OutputPath
    File or folder for the report. Default: NinjaOne-TicketReport-<timestamp>.html in the
    current directory. If you pass an existing folder, the file is created inside it.

.PARAMETER Statuses
    Optional allow-list of ticket statuses (case-insensitive, exact match). Leave it empty
    (the default) to include every status, custom ones too, except those in -ExcludeStatuses.

.PARAMETER ExcludeStatuses
    Statuses to leave out, case-insensitive, with * and ? wildcards. Default: *CLOSED*
    (any status containing the word CLOSED) and RESOLVED. Add your own closed-type custom
    statuses here, e.g. COMPLETED or *CANCEL*. Skipped statuses are listed in the console.

.PARAMETER ExcludeBoards
    Boards to ignore. Default: "My tickets", which is scoped to the logged-in technician
    and so is always empty for an API client. Tickets on it appear via other boards anyway.
    Pass @() to include every board.

.PARAMETER PageSize
    Tickets requested per API page. Default 200 (range 1-1000). Lower it if you hit JSON
    size limits on Windows PowerShell 5.1.

.PARAMETER SkipLastComment
    Skips the per-ticket log-entry call. Much faster on large tenants; the "Last Comment"
    column will be empty.

.PARAMETER NoOpen
    Do not open the report in the default browser when finished.

.PARAMETER SystemBoards
    Names of NinjaOne's built-in catch-all boards. A ticket on several boards counts toward
    every one of them, but the table's Board column shows only the other (custom) boards
    when a ticket has any, so a Facilities ticket reads "Facilities" instead of "All tickets".

.PARAMETER DumpRaw
    Troubleshooting: saves the raw JSON the API returns (the board list and every board
    page) to a NinjaOne-RawDump-<timestamp> folder next to the report. The dump contains
    ticket data, so review it before sharing.

.EXAMPLE
    .\Get-NinjaOneTicketReport.ps1 -Instance app.ninjarmm.com -ClientId abc123

    Prompts securely for the client secret, then builds the report with default settings.

.EXAMPLE
    .\Get-NinjaOneTicketReport.ps1 -Instance eu.ninjarmm.com -ClientId abc123 `
        -ClientSecret (Read-Host -AsSecureString) -OutputPath C:\Reports -NoOpen -SkipLastComment

    EU tenant, fast run (no per-ticket comment lookups), saved to C:\Reports, browser not opened.

.EXAMPLE
    $env:NINJA_INSTANCE='app.ninjarmm.com'; $env:NINJA_CLIENT_ID='abc123'; $env:NINJA_CLIENT_SECRET='...'
    .\Get-NinjaOneTicketReport.ps1 -NoOpen

    Reads all three values from environment variables, e.g. for a scheduled task.

.EXAMPLE
    .\Get-NinjaOneTicketReport.ps1 -Instance app.ninjarmm.com -ClientId abc123 `
        -ClientSecret (Read-Host -AsSecureString) -ExcludeStatuses '*CLOSED*',RESOLVED,COMPLETED,CANCELLED

    Also hides tickets whose custom statuses are "Completed" or "Cancelled".

.EXAMPLE
    .\Get-NinjaOneTicketReport.ps1 -Instance app.ninjarmm.com -ClientId abc123 `
        -ClientSecret (Read-Host -AsSecureString) -Statuses NEW,OPEN,'IN PROGRESS'

    Allow-list mode: only these statuses are included.

.EXAMPLE
    .\Get-NinjaOneTicketReport.ps1 -Instance app.ninjarmm.com -ClientId abc123 `
        -ClientSecret (Read-Host -AsSecureString) -ExcludeBoards @()

    Includes every board, including "My tickets" (which will show 0 for an API client).

.EXAMPLE
    .\Get-NinjaOneTicketReport.ps1 -Instance app.ninjarmm.com -ClientId abc123 `
        -ClientSecret (Read-Host -AsSecureString) -DumpRaw

    Troubleshooting run: also saves the raw API responses next to the report.

.LINK
    https://app.ninjarmm.com/apidocs/
#>
[CmdletBinding()]
param(
    [string]$Instance = $env:NINJA_INSTANCE,
    [string]$ClientId = $env:NINJA_CLIENT_ID,
    [object]$ClientSecret,
    [string]$Scope = 'monitoring management',
    [string]$OutputPath,
    [string[]]$Statuses = @(),
    [string[]]$ExcludeStatuses = @('*CLOSED*', 'RESOLVED'),
    [string[]]$ExcludeBoards = @('My tickets'),
    [ValidateRange(1, 1000)][int]$PageSize = 200,
    [switch]$SkipLastComment,
    [switch]$NoOpen,
    [switch]$DumpRaw,
    [string[]]$SystemBoards = @('Unassigned tickets', 'All tickets', 'Open tickets', 'My tickets')
)

# --- Environment setup --------------------------------------------------------
# Windows PowerShell 5.1 may default to older TLS versions.
try { [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12 } catch { }

# --- Resolve and validate inputs ----------------------------------------------
if ([string]::IsNullOrWhiteSpace($Instance)) {
    $Instance = Read-Host 'NinjaOne instance host (e.g. app.ninjarmm.com, eu.ninjarmm.com)'
}
if ([string]::IsNullOrWhiteSpace($ClientId)) {
    $ClientId = Read-Host 'NinjaOne API client ID'
}
if (-not $ClientSecret) { $ClientSecret = $env:NINJA_CLIENT_SECRET }
if (-not $ClientSecret) { $ClientSecret = Read-Host 'NinjaOne API client secret' -AsSecureString }

$Instance = ($Instance.Trim() -replace '^https?://', '') -replace '/.*$', ''
if ([string]::IsNullOrWhiteSpace($Instance) -or [string]::IsNullOrWhiteSpace($ClientId) -or -not $ClientSecret) {
    throw 'Instance, ClientId and ClientSecret are all required.'
}

$script:Instance     = $Instance
$script:ClientId     = $ClientId.Trim()
$script:Scope        = $Scope
$script:ClientSecret = if ($ClientSecret -is [securestring]) {
    [System.Net.NetworkCredential]::new('', $ClientSecret).Password
} else {
    [string]$ClientSecret
}
$script:Token       = $null
$script:TokenExpiry = [datetime]::MinValue

$TargetStatuses = @($Statuses | ForEach-Object { $_.Trim().ToUpper() } | Where-Object { $_ })
$ExcludeList    = @($ExcludeStatuses | ForEach-Object { $_.Trim().ToUpper() } | Where-Object { $_ })

if (-not $OutputPath) {
    $OutputPath = "NinjaOne-TicketReport-$(Get-Date -Format 'yyyy-MM-dd_HHmm').html"
}
$OutputPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputPath)
if (Test-Path -LiteralPath $OutputPath -PathType Container) {
    $OutputPath = Join-Path $OutputPath "NinjaOne-TicketReport-$(Get-Date -Format 'yyyy-MM-dd_HHmm').html"
}

$script:DumpDir = $null
if ($DumpRaw) {
    $script:DumpDir = Join-Path (Split-Path -Parent $OutputPath) "NinjaOne-RawDump-$(Get-Date -Format 'yyyy-MM-dd_HHmm')"
    [void](New-Item -ItemType Directory -Path $script:DumpDir -Force)
}

function Save-RawDump {
    param([string]$Name, $Data)
    if (-not $script:DumpDir) { return }
    try {
        $json = if ($null -eq $Data) { 'null' } else { $Data | ConvertTo-Json -Depth 20 }
        [System.IO.File]::WriteAllText((Join-Path $script:DumpDir "$Name.json"), $json, (New-Object System.Text.UTF8Encoding($false)))
    } catch {
        Write-Warning "Could not write raw dump '$Name': $($_.Exception.Message)"
    }
}

# --- 1. Authentication (cached, refreshed automatically) ----------------------
function Get-NinjaToken {
    if ($script:Token -and [datetime]::UtcNow.AddSeconds(60) -lt $script:TokenExpiry) {
        return $script:Token
    }
    $body = @{
        grant_type    = 'client_credentials'
        client_id     = $script:ClientId
        client_secret = $script:ClientSecret
        scope         = $script:Scope
    }
    $r = Invoke-RestMethod -Uri "https://$($script:Instance)/ws/oauth/token" -Method Post `
                           -Body $body -ContentType 'application/x-www-form-urlencoded'
    $script:Token = $r.access_token
    $ttl = if ($r.expires_in) { [int]$r.expires_in } else { 3600 }
    $script:TokenExpiry = [datetime]::UtcNow.AddSeconds($ttl)
    return $script:Token
}

# --- 2. API helpers -----------------------------------------------------------
# Retries once on 401 (forces a new token) and up to twice on 429/5xx. Throws on failure.
function Invoke-NinjaApi {
    param(
        [string]$Method = 'GET',
        [Parameter(Mandatory)][string]$Path,
        $Body
    )
    $uri = "https://$($script:Instance)$Path"
    for ($attempt = 1; $attempt -le 3; $attempt++) {
        $headers = @{ Authorization = "Bearer $(Get-NinjaToken)" }
        try {
            $p = @{ Uri = $uri; Method = $Method; Headers = $headers; UseBasicParsing = $true; ErrorAction = 'Stop' }
            if ($null -ne $Body) {
                $p.Body        = ($Body | ConvertTo-Json -Compress)
                $p.ContentType = 'application/json'
            }
            $resp = Invoke-WebRequest @p
            if ([string]::IsNullOrWhiteSpace($resp.Content)) { return $null }
            return ($resp.Content | ConvertFrom-Json)
        } catch {
            $status = $null
            if ($_.Exception.Response) { try { $status = [int]$_.Exception.Response.StatusCode } catch { } }
            if ($status -eq 401 -and $attempt -lt 3) {
                $script:Token = $null
                $script:TokenExpiry = [datetime]::MinValue
                continue
            }
            if (($status -eq 429 -or $status -ge 500) -and $attempt -lt 3) {
                Start-Sleep -Seconds (2 * $attempt)
                continue
            }
            throw
        }
    }
}

# GET that warns and returns $null instead of throwing.
function Invoke-NinjaGET {
    param([Parameter(Mandatory)][string]$Path)
    try { return (Invoke-NinjaApi -Method GET -Path $Path) }
    catch {
        Write-Warning "GET $Path failed: $($_.Exception.Message)"
        return $null
    }
}

# Normalises the different list shapes the API can return.
function ConvertTo-ItemList {
    param($Data)
    if ($null -eq $Data) { return @() }
    if ($Data -is [array]) { return @($Data | Where-Object { $null -ne $_ }) }
    foreach ($n in 'results', 'data', 'tickets', 'items') {
        if ($Data.PSObject.Properties[$n]) { return @($Data.$n | Where-Object { $null -ne $_ }) }
    }
    return @($Data)
}

# Plain upper-case string from a string or an object with name/displayName.
function Get-PlainText {
    param($Value)
    if ($null -eq $Value) { return '' }
    if ($Value -is [string]) { return $Value.Trim().ToUpper() }
    foreach ($n in 'name', 'displayName') {
        if ($Value.PSObject.Properties[$n] -and $Value.$n) { return ([string]$Value.$n).Trim().ToUpper() }
    }
    return ([string]$Value).Trim().ToUpper()
}

function Get-TicketKey {
    param($Ticket)
    if ($Ticket.id) { return "$($Ticket.id)" }
    if ($Ticket.ticketId) { return "$($Ticket.ticketId)" }
    return $null
}

# --- 3. Board ticket runner ---------------------------------------------------
# Pages with lastCursorId until a page is empty or contributes no new tickets, so the
# result does not depend on the server honouring the requested page size.
function Get-BoardTickets {
    param([int]$BoardId)
    $all    = New-Object System.Collections.Generic.List[object]
    $seen   = @{}
    $cursor = $null
    $page   = 0

    while ($true) {
        $page++
        $body = @{ pageSize = $PageSize }
        if ($cursor) { $body['lastCursorId'] = $cursor }

        try {
            $parsed = Invoke-NinjaApi -Method POST -Path "/v2/ticketing/trigger/board/$BoardId/run" -Body $body
        } catch {
            if ($page -eq 1) { Write-Warning "  Board $BoardId failed: $($_.Exception.Message)" }
            else             { Write-Verbose "Board $BoardId page $page stopped: $($_.Exception.Message)" }
            break
        }

        Save-RawDump -Name "board-$BoardId-page-$page" -Data $parsed
        $batch = @(ConvertTo-ItemList $parsed)
        if ($batch.Count -eq 0) { break }

        $added = 0
        foreach ($item in $batch) {
            $key = Get-TicketKey $item
            if ($key) {
                if ($seen.ContainsKey($key)) { continue }
                $seen[$key] = $true
            }
            $all.Add($item)
            $added++
        }
        if ($added -eq 0) { break }

        $next = $null
        if ($parsed -and $parsed.PSObject.Properties['lastCursorId'] -and $parsed.lastCursorId) {
            $next = $parsed.lastCursorId
        } elseif ($batch[-1].id) {
            $next = $batch[-1].id
        }
        if (-not $next -or "$next" -eq "$cursor") { break }
        $cursor = $next
    }
    return $all.ToArray()
}

# --- 4. Formatting helpers ----------------------------------------------------
function Get-EpochSeconds {
    param($Value)
    if (-not $Value) { return [long]0 }
    try { return [long][double]$Value } catch { return [long]0 }
}

function Format-NinjaDate {
    param([long]$Ts)
    if ($Ts -le 0) { return '&mdash;' }
    try { return ([System.DateTimeOffset]::FromUnixTimeSeconds($Ts)).LocalDateTime.ToString('dd MMM yyyy HH:mm') }
    catch { return '&mdash;' }
}

function Get-AgeDays {
    param([long]$Ts)
    if ($Ts -le 0) { return 0 }
    try {
        $created = ([System.DateTimeOffset]::FromUnixTimeSeconds($Ts)).LocalDateTime
        return [int]([datetime]::Now - $created).TotalDays
    } catch { return 0 }
}

function Get-PriorityRank {
    param([string]$Value)
    switch ($Value) { 'CRITICAL' { 0 } 'HIGH' { 1 } 'MEDIUM' { 2 } 'LOW' { 3 } default { 4 } }
}

function Get-SeverityRank {
    param([string]$Value)
    switch ($Value) { 'CRITICAL' { 0 } 'MAJOR' { 1 } 'MODERATE' { 2 } 'MINOR' { 3 } default { 4 } }
}

function Open-Report {
    param([string]$Path)
    try {
        if ($PSVersionTable.PSEdition -eq 'Desktop' -or $IsWindows) { Start-Process -FilePath $Path }
        elseif ($IsMacOS) { & open $Path }
        elseif ($IsLinux -and $env:DISPLAY) { & xdg-open $Path }
    } catch {
        Write-Verbose "Could not open the report automatically: $($_.Exception.Message)"
    }
}

# --- 5. HTML builder ----------------------------------------------------------
function Build-HTMLReport {
    param(
        [array]$Tickets,
        [hashtable]$BoardMap,
        [string]$HostName,
        [datetime]$Generated
    )

    $enc  = { param($s) [System.Net.WebUtility]::HtmlEncode([string]$s) }
    $inst = & $enc $HostName

    $Tickets       = @($Tickets)
    $totalTickets  = $Tickets.Count
    $countNew      = @($Tickets | Where-Object { $_.status -eq 'NEW' }).Count
    $countOpen     = @($Tickets | Where-Object { $_.status -eq 'OPEN' }).Count
    $countWaiting  = @($Tickets | Where-Object { $_.status -like 'WAITING*' }).Count
    $countPaused   = @($Tickets | Where-Object { $_.status -eq 'PAUSED' }).Count
    $countOther    = $totalTickets - $countNew - $countOpen - $countWaiting - $countPaused
    $countCritical = @($Tickets | Where-Object { $_.priority -eq 'CRITICAL' -or $_.severity -eq 'CRITICAL' }).Count
    $countHigh     = @($Tickets | Where-Object { $_.priority -eq 'HIGH' }).Count

    # Board summary cards - every known board is shown, even if empty
    $boardCards = foreach ($boardId in ($BoardMap.Keys | Sort-Object { $BoardMap[$_] })) {
        $bName    = & $enc $BoardMap[$boardId]
        $bTickets = @($Tickets | Where-Object { $_.boardIds -contains "$boardId" })
        $bNew     = @($bTickets | Where-Object { $_.status -eq 'NEW' }).Count
        $bOpen    = @($bTickets | Where-Object { $_.status -eq 'OPEN' }).Count
        $bWaiting = @($bTickets | Where-Object { $_.status -like 'WAITING*' }).Count
        $bPaused  = @($bTickets | Where-Object { $_.status -eq 'PAUSED' }).Count
        $bTotal   = $bTickets.Count
        $bOther   = $bTotal - $bNew - $bOpen - $bWaiting - $bPaused
@"
      <div class="board-card" data-boardname="$bName" onclick="filterByBoard(this)" title="Click to filter by this board">
        <div class="board-card-header">
          <span class="board-icon">&#128203;</span>
          <span class="board-name">$bName</span>
          <span class="board-total-badge">$bTotal</span>
        </div>
        <div class="board-status-pills">
          <span class="bpill bpill-new">NEW $bNew</span>
          <span class="bpill bpill-open">OPEN $bOpen</span>
          <span class="bpill bpill-waiting">WAITING $bWaiting</span>
          <span class="bpill bpill-paused">PAUSED $bPaused</span>
          <span class="bpill bpill-other">OTHER $bOther</span>
        </div>
      </div>
"@
    }
    $boardCards = $boardCards -join "`n"

    # Table rows, most urgent and oldest first
    $sorted = $Tickets | Sort-Object -Property @(
        @{ Expression = { Get-PriorityRank $_.priority } },
        @{ Expression = { Get-EpochSeconds $_.createTime } }
    )

    $rows = foreach ($t in $sorted) {
        $names = @($t.boardIds | ForEach-Object { if ($BoardMap["$_"]) { $BoardMap["$_"] } else { "Board $_" } })
        $custom = @($names | Where-Object { $SystemBoards -notcontains $_ })
        $shown = if ($custom.Count -gt 0) { $custom } else { @($names | Select-Object -First 1) }
        $boardHtml   = & $enc ($shown -join ', ')
        $boardFilter = & $enc ($names -join '|')
        $assignee  = if ($t.resolvedAssignee) { $t.resolvedAssignee } else { 'Unassigned' }
        $assigneeHtml = & $enc $assignee

        $statusClass = switch -Wildcard ($t.status) {
            'NEW'      { 'status-new' }
            'OPEN'     { 'status-open' }
            'WAITING*' { 'status-waiting' }
            'PAUSED'   { 'status-paused' }
            default    { 'status-other' }
        }
        $priorityClass = switch ($t.priority) {
            'CRITICAL' { 'pri-critical' } 'HIGH' { 'pri-high' } 'MEDIUM' { 'pri-medium' } 'LOW' { 'pri-low' } default { 'pri-none' }
        }
        $severityClass = switch ($t.severity) {
            'CRITICAL' { 'sev-critical' } 'MAJOR' { 'sev-major' } 'MODERATE' { 'sev-moderate' } 'MINOR' { 'sev-minor' } default { 'sev-none' }
        }
        $priorityLabel = if ($t.priority) { $t.priority } else { 'NONE' }
        $severityLabel = if ($t.severity) { $t.severity } else { 'NONE' }
        $priRank = Get-PriorityRank $priorityLabel
        $sevRank = Get-SeverityRank $severityLabel

        $createdTs = Get-EpochSeconds $t.createTime
        $updatedTs = Get-EpochSeconds $t.lastCommentTime
        $ageDays   = Get-AgeDays $createdTs
        $ageClass  = if ($ageDays -ge 14) { 'age-old' } elseif ($ageDays -ge 7) { 'age-warn' } else { 'age-ok' }
        $ageLabel  = if ($ageDays -eq 0) { 'Today' } elseif ($ageDays -eq 1) { '1 day' } else { "$ageDays days" }

        $subject = if ($t.subject) { & $enc $t.subject }
                   elseif ($t.title) { & $enc $t.title }
                   else { "<span class='muted'>No subject</span>" }
        $ticketId   = Get-TicketKey $t
        if (-not $ticketId) { $ticketId = '' }
        $ticketCell = if ($ticketId) {
            "<a href=""https://$inst/#/ticketing/ticket/$(& $enc $ticketId)"" target=""_blank"" rel=""noopener noreferrer"">#$(& $enc $ticketId)</a>"
        } else { '&mdash;' }
        $idSort  = if ($ticketId -match '^\d+$') { $ticketId } else { '0' }
        $created = Format-NinjaDate $createdTs
        $updated = Format-NinjaDate $updatedTs
        $statusHtml = & $enc $t.status
@"
        <tr data-status="$($statusHtml.ToLower())" data-priority="$($priorityLabel.ToLower())" data-severity="$($severityLabel.ToLower())" data-board="$boardFilter">
          <td class="ticket-id" data-sort="$idSort">$ticketCell</td>
          <td class="ticket-subject">$subject</td>
          <td><span class="status-chip $statusClass">$statusHtml</span></td>
          <td data-sort="$priRank"><span class="pri-chip $priorityClass">$priorityLabel</span></td>
          <td data-sort="$sevRank"><span class="sev-chip $severityClass">$severityLabel</span></td>
          <td class="board-cell">$boardHtml</td>
          <td class="assignee-cell">$assigneeHtml</td>
          <td class="date-cell" data-sort="$createdTs">$created</td>
          <td class="date-cell" data-sort="$updatedTs">$updated</td>
          <td data-sort="$ageDays"><span class="age-chip $ageClass">$ageLabel</span></td>
        </tr>
"@
    }
    $rows = $rows -join "`n"

    $generatedStr = $Generated.ToString("dddd, MMMM d yyyy 'at' h:mm tt")

    return @"
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="UTF-8" /><meta name="viewport" content="width=device-width, initial-scale=1.0" />
  <title>NinjaOne Ticket Report &mdash; $inst</title>
  <link href="https://fonts.googleapis.com/css2?family=IBM+Plex+Mono:wght@400;600&family=IBM+Plex+Sans:wght@300;400;500;600&display=swap" rel="stylesheet" />
  <style>
    *,*::before,*::after{box-sizing:border-box;margin:0;padding:0}
    :root{--bg:#0d1117;--surface:#161b22;--surface2:#1c2128;--border:#30363d;--text:#e6edf3;--text-muted:#7d8590;--accent:#58a6ff;--green:#3fb950;--yellow:#d29922;--red:#f85149;--orange:#e3673a;--purple:#bc8cff;--teal:#39c5cf;--radius:6px}
    body{background:var(--bg);color:var(--text);font-family:'IBM Plex Sans',sans-serif;font-size:14px;line-height:1.5;min-height:100vh}
    header{background:var(--surface);border-bottom:1px solid var(--border);padding:28px 40px 0}
    .header-top{display:flex;align-items:flex-start;justify-content:space-between;gap:20px;flex-wrap:wrap;padding-bottom:24px}
    .logo-row{display:flex;align-items:center;gap:12px;margin-bottom:6px}
    .logo-icon{width:36px;height:36px;background:var(--teal);border-radius:8px;display:flex;align-items:center;justify-content:center;font-size:18px}
    h1{font-size:22px;font-weight:600;letter-spacing:-0.3px}
    .subtitle{color:var(--text-muted);font-size:13px;font-family:'IBM Plex Mono',monospace}
    .generated{text-align:right;color:var(--text-muted);font-size:12px;font-family:'IBM Plex Mono',monospace;line-height:1.8}
    .generated strong{color:var(--text)}
    .stats-grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(150px,1fr));gap:1px;background:var(--border);border-top:1px solid var(--border)}
    .stat-card{background:var(--surface);padding:16px 20px}
    .stat-label{font-size:11px;text-transform:uppercase;letter-spacing:0.8px;color:var(--text-muted);margin-bottom:6px}
    .stat-value{font-size:28px;font-weight:600;font-family:'IBM Plex Mono',monospace;line-height:1}
    .stat-sub{font-size:11px;color:var(--text-muted);margin-top:4px}
    .c-blue{color:var(--accent)}.c-teal{color:var(--teal)}.c-green{color:var(--green)}.c-yellow{color:var(--yellow)}.c-purple{color:var(--purple)}.c-red{color:var(--red)}.c-orange{color:var(--orange)}
    .boards-section{padding:32px 40px 24px;border-bottom:1px solid var(--border)}
    .section-title{font-size:13px;font-weight:600;text-transform:uppercase;letter-spacing:0.8px;color:var(--text-muted);margin-bottom:16px}
    .boards-grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(280px,1fr));gap:12px}
    .board-card{background:var(--surface);border:1px solid var(--border);border-radius:8px;padding:16px 18px;transition:border-color .15s,background .15s;cursor:pointer}
    .board-card:hover{border-color:var(--accent)}
    .board-card.active{border-color:var(--teal);background:#0d2a2a}
    .board-card-header{display:flex;align-items:center;gap:10px;margin-bottom:12px}
    .board-icon{font-size:16px;flex-shrink:0}
    .board-name{font-size:14px;font-weight:600;color:var(--text);flex:1;white-space:nowrap;overflow:hidden;text-overflow:ellipsis}
    .board-total-badge{background:var(--surface2);border:1px solid var(--border);border-radius:20px;font-family:'IBM Plex Mono',monospace;font-size:12px;font-weight:600;padding:1px 10px;color:var(--text);flex-shrink:0}
    .board-status-pills{display:flex;gap:6px;flex-wrap:wrap}
    .bpill{font-size:11px;font-weight:600;padding:2px 8px;border-radius:4px;font-family:'IBM Plex Mono',monospace}
    .bpill-new{background:#1a2d3a;color:var(--teal);border:1px solid #39c5cf44}
    .bpill-open{background:#1a2d1a;color:var(--green);border:1px solid #3fb95044}
    .bpill-waiting{background:#1a2035;color:#79c0ff;border:1px solid #79c0ff44}
    .bpill-paused{background:#2d1f3a;color:var(--purple);border:1px solid #bc8cff44}
    .bpill-other{background:var(--surface2);color:var(--text-muted);border:1px solid var(--border)}
    main{padding:32px 40px}
    .toolbar{display:flex;align-items:center;gap:12px;margin-bottom:16px;flex-wrap:wrap}
    .toolbar input{background:var(--surface);border:1px solid var(--border);border-radius:var(--radius);color:var(--text);font-family:'IBM Plex Sans',sans-serif;font-size:13px;padding:7px 12px;outline:none;width:280px;transition:border-color .15s}
    .toolbar input:focus{border-color:var(--accent)}
    .toolbar input::placeholder{color:var(--text-muted)}
    .filter-btns{display:flex;gap:6px;flex-wrap:wrap}
    .filter-btn{background:var(--surface2);border:1px solid var(--border);border-radius:var(--radius);color:var(--text-muted);cursor:pointer;font-family:'IBM Plex Sans',sans-serif;font-size:12px;padding:5px 12px;transition:all .15s}
    .filter-btn:hover,.filter-btn.active{background:var(--accent);border-color:var(--accent);color:#fff}
    .filter-btn.f-new.active{background:var(--teal);border-color:var(--teal)}
    .filter-btn.f-open.active{background:#2ea043;border-color:#2ea043}
    .filter-btn.f-waiting.active{background:#1158a7;border-color:#1158a7}
    .filter-btn.f-paused.active{background:#6e40c9;border-color:#6e40c9}
    .filter-btn.f-other.active{background:#4b5563;border-color:#4b5563}
    .filter-btn.f-critical.active{background:#c0392b;border-color:#c0392b}
    .row-count{margin-left:auto;font-size:12px;color:var(--text-muted);font-family:'IBM Plex Mono',monospace}
    .table-wrap{border:1px solid var(--border);border-radius:8px;overflow:hidden;overflow-x:auto}
    table{width:100%;border-collapse:collapse}
    thead{background:var(--surface2)}
    th{padding:10px 14px;text-align:left;font-size:11px;font-weight:600;text-transform:uppercase;letter-spacing:0.7px;color:var(--text-muted);border-bottom:1px solid var(--border);cursor:pointer;user-select:none;white-space:nowrap}
    th:hover{color:var(--text)}
    th .sort-icon{margin-left:4px;opacity:0.4}
    th.sorted .sort-icon{opacity:1;color:var(--accent)}
    th.no-sort{cursor:default}
    tbody tr{border-bottom:1px solid var(--border);transition:background .1s}
    tbody tr:last-child{border-bottom:none}
    tbody tr:hover{background:var(--surface2)}
    tbody tr.hidden{display:none}
    td{padding:10px 14px;vertical-align:top}
    .ticket-id{font-family:'IBM Plex Mono',monospace;font-size:12px;color:var(--text-muted);white-space:nowrap}
    .ticket-id a{color:var(--teal);text-decoration:none;transition:opacity .15s}
    .ticket-id a:hover{opacity:.75;text-decoration:underline}
    .ticket-subject{font-size:13px;max-width:320px;white-space:normal;word-break:break-word}
    .board-cell{font-size:12px;color:var(--text-muted);white-space:nowrap}
    .assignee-cell{font-size:12px;white-space:nowrap}
    .date-cell{font-family:'IBM Plex Mono',monospace;font-size:11px;color:var(--text-muted);white-space:nowrap}
    .muted{color:var(--text-muted)}
    .status-chip{display:inline-block;font-size:11px;font-weight:600;padding:2px 8px;border-radius:4px;white-space:nowrap;font-family:'IBM Plex Mono',monospace}
    .status-new{background:#1a2d3a;color:var(--teal);border:1px solid #39c5cf44}
    .status-open{background:#1a2d1a;color:var(--green);border:1px solid #3fb95044}
    .status-waiting{background:#1a2035;color:#79c0ff;border:1px solid #79c0ff44}
    .status-paused{background:#2d1f3a;color:var(--purple);border:1px solid #bc8cff44}
    .status-other{background:var(--surface2);color:var(--text-muted);border:1px solid var(--border)}
    .pri-chip{display:inline-block;font-size:11px;font-weight:600;padding:2px 8px;border-radius:4px;white-space:nowrap;font-family:'IBM Plex Mono',monospace}
    .pri-critical{background:#3d1a1a;color:#ff6b6b;border:1px solid #f8514933}
    .pri-high{background:#3a2010;color:var(--orange);border:1px solid #e3673a44}
    .pri-medium{background:#2d2210;color:var(--yellow);border:1px solid #d2992244}
    .pri-low{background:#1a2d1a;color:var(--green);border:1px solid #3fb95044}
    .pri-none{background:var(--surface2);color:var(--text-muted);border:1px solid var(--border)}
    .sev-chip{display:inline-block;font-size:11px;font-weight:600;padding:2px 8px;border-radius:4px;white-space:nowrap;font-family:'IBM Plex Mono',monospace}
    .sev-critical{background:#3d1a1a;color:#ff6b6b;border:1px solid #f8514933}
    .sev-major{background:#3a2010;color:var(--orange);border:1px solid #e3673a44}
    .sev-moderate{background:#2d2210;color:var(--yellow);border:1px solid #d2992244}
    .sev-minor{background:#1a2d1a;color:var(--green);border:1px solid #3fb95044}
    .sev-none{background:var(--surface2);color:var(--text-muted);border:1px solid var(--border)}
    .age-chip{display:inline-block;font-size:11px;font-family:'IBM Plex Mono',monospace;padding:2px 7px;border-radius:4px;white-space:nowrap}
    .age-ok{background:#1a2d1a;color:var(--green);border:1px solid #3fb95033}
    .age-warn{background:#2d2210;color:var(--yellow);border:1px solid #d2992233}
    .age-old{background:#3d1a1a;color:#ff6b6b;border:1px solid #f8514933}
    .summary-section{padding:40px 40px 32px;border-top:1px solid var(--border);background:var(--surface)}
    .summary-title{font-size:16px;font-weight:600;color:var(--text);margin-bottom:4px}
    .summary-subtitle{font-size:12px;color:var(--text-muted);font-family:'IBM Plex Mono',monospace;margin-bottom:28px}
    .summary-chart-area{display:flex;align-items:center;gap:48px;flex-wrap:wrap}
    .donut-wrap{position:relative;width:220px;height:220px;flex-shrink:0}
    .donut-center{position:absolute;top:50%;left:50%;transform:translate(-50%,-50%);text-align:center;pointer-events:none}
    .donut-big{font-size:32px;font-weight:600;font-family:'IBM Plex Mono',monospace;color:var(--text);line-height:1}
    .donut-label{font-size:11px;color:var(--text-muted);margin-top:5px;text-transform:uppercase;letter-spacing:0.6px}
    .summary-legend{display:flex;flex-direction:column;gap:14px;min-width:280px}
    .legend-item{display:flex;align-items:center;justify-content:space-between;gap:12px}
    .legend-left{display:flex;align-items:center;gap:10px}
    .legend-dot{width:12px;height:12px;border-radius:50%;flex-shrink:0}
    .legend-name{font-size:13px;color:var(--text);min-width:70px}
    .legend-right{display:flex;align-items:center;gap:12px}
    .legend-count{font-family:'IBM Plex Mono',monospace;font-size:15px;font-weight:600;color:var(--text);min-width:50px;text-align:right}
    .legend-pct{font-family:'IBM Plex Mono',monospace;font-size:11px;color:var(--text-muted);min-width:44px;text-align:right}
    .legend-bar-track{width:120px;height:4px;background:var(--border);border-radius:2px;overflow:hidden}
    .legend-bar-fill{height:100%;border-radius:2px}
    footer{padding:20px 40px;border-top:1px solid var(--border);color:var(--text-muted);font-size:12px;font-family:'IBM Plex Mono',monospace;display:flex;justify-content:space-between;flex-wrap:wrap;gap:8px}
    .no-results{display:none}
    .no-results td{text-align:center;padding:32px;color:var(--text-muted)}
  </style>
</head>
<body>
<header>
  <div class="header-top">
    <div>
      <div class="logo-row"><div class="logo-icon">&#127915;</div><h1>Ticket Report</h1></div>
      <div class="subtitle">$inst &nbsp;&middot;&nbsp; NinjaOne RMM</div>
    </div>
    <div class="generated"><strong>Generated</strong><br>$generatedStr</div>
  </div>
  <div class="stats-grid">
    <div class="stat-card"><div class="stat-label">Total Tickets</div><div class="stat-value c-blue">$totalTickets</div><div class="stat-sub">all included statuses</div></div>
    <div class="stat-card"><div class="stat-label">New</div><div class="stat-value c-teal">$countNew</div><div class="stat-sub">awaiting assignment</div></div>
    <div class="stat-card"><div class="stat-label">Open</div><div class="stat-value c-green">$countOpen</div><div class="stat-sub">actively worked</div></div>
    <div class="stat-card"><div class="stat-label">Waiting</div><div class="stat-value c-blue">$countWaiting</div><div class="stat-sub">waiting / waiting on user / vendor</div></div>
    <div class="stat-card"><div class="stat-label">Paused</div><div class="stat-value c-purple">$countPaused</div><div class="stat-sub">on hold</div></div>
    <div class="stat-card"><div class="stat-label">Other</div><div class="stat-value" style="color:var(--text-muted)">$countOther</div><div class="stat-sub">custom statuses</div></div>
    <div class="stat-card"><div class="stat-label">Critical</div><div class="stat-value c-red">$countCritical</div><div class="stat-sub">highest priority</div></div>
    <div class="stat-card"><div class="stat-label">High</div><div class="stat-value c-orange">$countHigh</div><div class="stat-sub">escalated items</div></div>
  </div>
</header>

<div class="boards-section">
  <div class="section-title">Boards</div>
  <div class="boards-grid">
$boardCards
  </div>
</div>

<main>
  <div class="toolbar">
    <input type="text" id="searchBox" placeholder="Search ticket, subject, board, assignee..." oninput="applyFilters()" />
    <div class="filter-btns">
      <button class="filter-btn active"     data-filter="all"      onclick="setFilter(this)">All</button>
      <button class="filter-btn f-new"      data-filter="new"      onclick="setFilter(this)">New</button>
      <button class="filter-btn f-open"     data-filter="open"     onclick="setFilter(this)">Open</button>
      <button class="filter-btn f-waiting"  data-filter="waiting"  onclick="setFilter(this)">Waiting</button>
      <button class="filter-btn f-paused"   data-filter="paused"   onclick="setFilter(this)">Paused</button>
      <button class="filter-btn f-other"    data-filter="other"    onclick="setFilter(this)">Other</button>
      <button class="filter-btn f-critical" data-filter="critical" onclick="setFilter(this)">Critical</button>
    </div>
    <span class="row-count" id="rowCount"></span>
  </div>
  <div class="table-wrap">
    <table id="ticketTable">
      <thead>
        <tr>
          <th onclick="sortTable(0)" data-col="0">ID <span class="sort-icon">&#8645;</span></th>
          <th class="no-sort">Subject</th>
          <th onclick="sortTable(2)" data-col="2">Status <span class="sort-icon">&#8645;</span></th>
          <th onclick="sortTable(3)" data-col="3">Priority <span class="sort-icon">&#8645;</span></th>
          <th onclick="sortTable(4)" data-col="4">Severity <span class="sort-icon">&#8645;</span></th>
          <th onclick="sortTable(5)" data-col="5">Board <span class="sort-icon">&#8645;</span></th>
          <th onclick="sortTable(6)" data-col="6">Assignee <span class="sort-icon">&#8645;</span></th>
          <th onclick="sortTable(7)" data-col="7">Created <span class="sort-icon">&#8645;</span></th>
          <th onclick="sortTable(8)" data-col="8">Last Comment <span class="sort-icon">&#8645;</span></th>
          <th onclick="sortTable(9)" data-col="9">Age <span class="sort-icon">&#8645;</span></th>
        </tr>
      </thead>
      <tbody>
$rows
        <tr class="no-results" id="noResults">
          <td colspan="10">No tickets match the current filter.</td>
        </tr>
      </tbody>
    </table>
  </div>
</main>

<section class="summary-section">
  <h2 class="summary-title">Status Breakdown</h2>
  <p class="summary-subtitle">$inst &nbsp;&middot;&nbsp; NinjaOne RMM</p>
  <div class="summary-chart-area">
    <div class="donut-wrap">
      <canvas id="donutChart" width="220" height="220"></canvas>
      <div class="donut-center"><div class="donut-big" id="donutTotal">0</div><div class="donut-label">Total Tickets</div></div>
    </div>
    <div class="summary-legend">
      <div class="legend-item"><div class="legend-left"><span class="legend-dot" style="background:#39c5cf"></span><span class="legend-name">New</span></div><div class="legend-right"><div class="legend-bar-track"><div class="legend-bar-fill" id="bar-new" style="background:#39c5cf;width:0%"></div></div><span class="legend-count">$countNew</span><span class="legend-pct" id="pct-new"></span></div></div>
      <div class="legend-item"><div class="legend-left"><span class="legend-dot" style="background:#3fb950"></span><span class="legend-name">Open</span></div><div class="legend-right"><div class="legend-bar-track"><div class="legend-bar-fill" id="bar-open" style="background:#3fb950;width:0%"></div></div><span class="legend-count">$countOpen</span><span class="legend-pct" id="pct-open"></span></div></div>
      <div class="legend-item"><div class="legend-left"><span class="legend-dot" style="background:#79c0ff"></span><span class="legend-name">Waiting</span></div><div class="legend-right"><div class="legend-bar-track"><div class="legend-bar-fill" id="bar-waiting" style="background:#79c0ff;width:0%"></div></div><span class="legend-count">$countWaiting</span><span class="legend-pct" id="pct-waiting"></span></div></div>
      <div class="legend-item"><div class="legend-left"><span class="legend-dot" style="background:#bc8cff"></span><span class="legend-name">Paused</span></div><div class="legend-right"><div class="legend-bar-track"><div class="legend-bar-fill" id="bar-paused" style="background:#bc8cff;width:0%"></div></div><span class="legend-count">$countPaused</span><span class="legend-pct" id="pct-paused"></span></div></div>
      <div class="legend-item"><div class="legend-left"><span class="legend-dot" style="background:#7d8590"></span><span class="legend-name">Other</span></div><div class="legend-right"><div class="legend-bar-track"><div class="legend-bar-fill" id="bar-other" style="background:#7d8590;width:0%"></div></div><span class="legend-count">$countOther</span><span class="legend-pct" id="pct-other"></span></div></div>
    </div>
  </div>
</section>

<footer>
  <span>NinjaOne Ticket Report &nbsp;&middot;&nbsp; $inst</span>
  <span>Generated $generatedStr</span>
</footer>

<script>
  let currentFilter='all',currentBoard='',sortCol=-1,sortAsc=true;
  function applyFilters(){
    const search=document.getElementById('searchBox').value.toLowerCase();
    const rows=document.querySelectorAll('#ticketTable tbody tr:not(.no-results)');
    let visible=0;
    rows.forEach(row=>{
      const text=row.innerText.toLowerCase();
      const status=(row.dataset.status||'').toLowerCase();
      const priority=(row.dataset.priority||'').toLowerCase();
      const severity=(row.dataset.severity||'').toLowerCase();
      const board=(row.dataset.board||'').toLowerCase();
      let show=text.includes(search);
      if(show){
        if(currentFilter==='new')show=status==='new';
        else if(currentFilter==='open')show=status==='open';
        else if(currentFilter==='waiting')show=status.indexOf('waiting')===0;
        else if(currentFilter==='paused')show=status==='paused';
        else if(currentFilter==='other')show=!(status==='new'||status==='open'||status==='paused'||status.indexOf('waiting')===0);
        else if(currentFilter==='critical')show=priority==='critical'||severity==='critical';
      }
      if(show&&currentBoard)show=board.split('|').indexOf(currentBoard.toLowerCase())>=0;
      row.classList.toggle('hidden',!show);
      if(show)visible++;
    });
    document.getElementById('rowCount').textContent=visible+' ticket'+(visible!==1?'s':'');
    document.getElementById('noResults').style.display=visible===0?'table-row':'none';
  }
  function setFilter(btn){
    document.querySelectorAll('.filter-btn').forEach(b=>b.classList.remove('active'));
    btn.classList.add('active');currentFilter=btn.dataset.filter;applyFilters();
  }
  function filterByBoard(card){
    const name=card.dataset.boardname;
    if(currentBoard===name){
      currentBoard='';
      document.querySelectorAll('.board-card').forEach(c=>c.classList.remove('active'));
    } else {
      currentBoard=name;
      document.querySelectorAll('.board-card').forEach(c=>c.classList.remove('active'));
      card.classList.add('active');
    }
    applyFilters();
  }
  function sortKey(row,col){
    const cell=row.cells[col];
    if(!cell)return '';
    if(cell.dataset.sort!==undefined)return cell.dataset.sort;
    return cell.innerText.trim();
  }
  function sortTable(col){
    if(sortCol===col){sortAsc=!sortAsc;}else{sortCol=col;sortAsc=true;}
    document.querySelectorAll('th').forEach((th,i)=>{
      th.classList.toggle('sorted',i===col);
      const icon=th.querySelector('.sort-icon');
      if(icon)icon.textContent=(i===col)?(sortAsc?'\u2191':'\u2193'):'\u21C5';
    });
    const tbody=document.querySelector('#ticketTable tbody');
    const rows=Array.from(tbody.querySelectorAll('tr:not(.no-results)'));
    const isNum=s=>/^-?\d+(\.\d+)?$/.test(s);
    rows.sort((a,b)=>{
      const av=sortKey(a,col),bv=sortKey(b,col);
      const cmp=(isNum(av)&&isNum(bv))?(parseFloat(av)-parseFloat(bv)):av.localeCompare(bv);
      return sortAsc?cmp:-cmp;
    });
    rows.forEach(r=>tbody.appendChild(r));
    tbody.appendChild(document.getElementById('noResults'));
    applyFilters();
  }
  (function(){
    const segments=[
      {value:$countNew,color:'#39c5cf',pctId:'pct-new',barId:'bar-new'},
      {value:$countOpen,color:'#3fb950',pctId:'pct-open',barId:'bar-open'},
      {value:$countWaiting,color:'#79c0ff',pctId:'pct-waiting',barId:'bar-waiting'},
      {value:$countPaused,color:'#bc8cff',pctId:'pct-paused',barId:'bar-paused'},
      {value:$countOther,color:'#7d8590',pctId:'pct-other',barId:'bar-other'},
    ];
    const total=segments.reduce((s,d)=>s+d.value,0);
    document.getElementById('donutTotal').textContent=total.toLocaleString();
    const canvas=document.getElementById('donutChart');
    if(!canvas)return;
    const ctx=canvas.getContext('2d');
    const cx=110,cy=110,radius=82,lw=26,GAP=0.045;
    ctx.beginPath();ctx.arc(cx,cy,radius,0,Math.PI*2);ctx.strokeStyle='#21262d';ctx.lineWidth=lw;ctx.stroke();
    if(total===0)return;
    let angle=-Math.PI/2;
    segments.forEach(seg=>{
      const pct=seg.value/total;
      const pctEl=document.getElementById(seg.pctId),barEl=document.getElementById(seg.barId);
      if(pctEl)pctEl.textContent=(pct*100).toFixed(1)+'%';
      if(barEl)barEl.style.width=(pct*100).toFixed(1)+'%';
      if(seg.value===0)return;
      const sweep=pct*Math.PI*2-GAP;
      ctx.beginPath();ctx.arc(cx,cy,radius,angle+GAP/2,angle+GAP/2+sweep);
      ctx.strokeStyle=seg.color;ctx.lineWidth=lw;ctx.lineCap='round';ctx.stroke();
      angle+=pct*Math.PI*2;
    });
  })();
  applyFilters();
</script>
</body>
</html>
"@
}

# --- 6. Main ------------------------------------------------------------------
try {
    Write-Host "`nConnecting to NinjaOne ($($script:Instance))..." -ForegroundColor Cyan
    try { [void](Get-NinjaToken) }
    catch {
        throw "Authentication failed: $($_.Exception.Message). Check the instance region, client ID and secret."
    }
    Write-Host "Authenticated successfully.`n" -ForegroundColor Green

    # Boards
    Write-Host 'Fetching boards...' -ForegroundColor Cyan
    $boardMap  = @{}
    $rawBoards = Invoke-NinjaGET -Path '/v2/ticketing/trigger/boards'
    Save-RawDump -Name 'boards' -Data $rawBoards
    $boardList = @(ConvertTo-ItemList $rawBoards)
    foreach ($b in $boardList) {
        if ($b.name -eq 'Deleted tickets' -or $ExcludeBoards -contains $b.name) { continue }
        $boardMap["$($b.id)"] = if ($b.name) { $b.name } else { "Board $($b.id)" }
    }

    if ($boardMap.Count -eq 0) {
        Write-Warning @"
No boards returned from GET /v2/ticketing/trigger/boards.

This usually means the API client does not have Ticketing permissions.
To fix:
  1. Log into NinjaOne > Administration > Apps > API
  2. Edit the client: $($script:ClientId)
  3. Enable the Ticketing permission
  4. Save and re-run this script
"@
        exit 0
    }
    Write-Host "Found $($boardMap.Count) board(s): $($boardMap.Values -join ', ')`n" -ForegroundColor Green

    # Technicians (assignees)
    Write-Host 'Fetching technicians...' -ForegroundColor Cyan
    $userMap = @{}
    foreach ($u in @(ConvertTo-ItemList (Invoke-NinjaGET -Path '/v2/user/technicians'))) {
        $name = "$($u.firstName) $($u.lastName)".Trim()
        if (-not $name) { $name = $u.email }
        if (-not $name) { $name = "User $($u.id)" }
        if ($u.id)  { $userMap["$($u.id)"] = $name }
        if ($u.uid) { $userMap["$($u.uid)"] = $name }
    }
    Write-Host "  Technicians: $($userMap.Count)`n" -ForegroundColor Green

    # Tickets
    Write-Host 'Fetching tickets from all boards...' -ForegroundColor Cyan
    $byKey   = @{}
    $tickets = New-Object System.Collections.Generic.List[object]
    foreach ($boardId in $boardMap.Keys) {
        Write-Host "  Board '$($boardMap[$boardId])' (ID $boardId)" -NoNewline
        $boardTickets = @(Get-BoardTickets -BoardId ([int]$boardId))
        Write-Host "  -> $($boardTickets.Count) ticket(s)" -ForegroundColor Green
        if ($boardTickets.Count -gt 0) {
            $mix = $boardTickets | Group-Object -Property { Get-PlainText $_.status } |
                   ForEach-Object { "$(if ($_.Name) { $_.Name } else { '(blank)' }) x$($_.Count)" }
            Write-Host "     statuses: $($mix -join ', ')" -ForegroundColor DarkGray
        }
        foreach ($t in $boardTickets) {
            $key = Get-TicketKey $t
            # Same ticket on another board: record the extra board, keep one copy
            if ($key -and $byKey.ContainsKey($key)) {
                $existing = $byKey[$key]
                if ($existing.boardIds -notcontains "$boardId") { $existing.boardIds.Add("$boardId") }
                continue
            }
            $ids = New-Object System.Collections.Generic.List[string]
            $ids.Add("$boardId")
            $t | Add-Member -NotePropertyName 'boardIds' -NotePropertyValue $ids -Force
            if ($key) { $byKey[$key] = $t }
            $tickets.Add($t)
        }
    }

    # Normalise status / priority / severity to plain upper-case strings
    foreach ($t in $tickets) {
        $st = Get-PlainText $t.status
        if (-not $st) { $st = 'UNKNOWN' }
        $t | Add-Member -NotePropertyName 'status'   -NotePropertyValue $st   -Force
        $t | Add-Member -NotePropertyName 'priority' -NotePropertyValue (Get-PlainText $t.priority) -Force
        $t | Add-Member -NotePropertyName 'severity' -NotePropertyValue (Get-PlainText $t.severity) -Force
    }

    $keep = { param($s) (($TargetStatuses.Count -eq 0) -or ($TargetStatuses -contains $s)) -and (@($ExcludeList | Where-Object { $s -like $_ }).Count -eq 0) }
    $skipped = @($tickets | Where-Object { -not (& $keep $_.status) } | Group-Object -Property status)
    if ($skipped.Count -gt 0) {
        $txt = ($skipped | ForEach-Object { "$($_.Name) x$($_.Count)" }) -join ', '
        Write-Host "  Skipped (excluded or not in -Statuses): $txt" -ForegroundColor DarkYellow
    }
    $allTickets = @($tickets | Where-Object { & $keep $_.status })
    $known = @('NEW', 'OPEN', 'PAUSED')
    $others = @($allTickets | Where-Object { $known -notcontains $_.status -and $_.status -notlike 'WAITING*' } | Group-Object -Property status)
    if ($others.Count -gt 0) {
        $txt = ($others | ForEach-Object { "$($_.Name) x$($_.Count)" }) -join ', '
        Write-Host "  Other statuses included: $txt" -ForegroundColor DarkGray
    }
    Write-Host "`nTickets included in report: $($allTickets.Count)`n" -ForegroundColor Green

    # Enrich: assignee (only if the board response has no assignee field) and last comment time
    if ($allTickets.Count -gt 0) {
        Write-Host "Enriching $($allTickets.Count) ticket(s)..." -ForegroundColor Cyan
        $i = 0
        foreach ($t in $allTickets) {
            $i++
            $tid = Get-TicketKey $t
            Write-Progress -Activity 'Enriching tickets' -Status "Ticket $tid ($i of $($allTickets.Count))" `
                           -PercentComplete (($i / $allTickets.Count) * 100)
            if (-not $tid) { continue }

            # Assignee
            $assigneeId = $null
            if ($t.assignedAppUserId) { $assigneeId = "$($t.assignedAppUserId)" }
            elseif ($t.assigneeUid)   { $assigneeId = "$($t.assigneeUid)" }
            elseif (-not $t.PSObject.Properties['assignedAppUserId'] -and -not $t.PSObject.Properties['assigneeUid']) {
                $detail = Invoke-NinjaGET -Path "/v2/ticketing/ticket/$tid"
                if ($detail) {
                    if ($detail.assignedAppUserId) { $assigneeId = "$($detail.assignedAppUserId)" }
                    elseif ($detail.assigneeUid)   { $assigneeId = "$($detail.assigneeUid)" }
                }
            }
            if ($assigneeId) {
                $who = if ($userMap[$assigneeId]) { $userMap[$assigneeId] } else { "User $assigneeId" }
                $t | Add-Member -NotePropertyName 'resolvedAssignee' -NotePropertyValue $who -Force
            }

            # Last comment time
            $lastCommentTs = [long]0
            if (-not $SkipLastComment) {
                $entries = @(ConvertTo-ItemList (Invoke-NinjaGET -Path "/v2/ticketing/ticket/$tid/log-entry"))
                if ($entries.Count -gt 0) {
                    $comments = @($entries | Where-Object {
                        $_.type -eq 'COMMENT' -or $_.type -eq 'DESCRIPTION' -or
                        $_.type -eq 'REPLY'   -or $_.appUserContactId -or $_.body
                    })
                    if ($comments.Count -eq 0) { $comments = $entries }   # fallback: any log entry
                    $newest = $comments | Sort-Object { Get-EpochSeconds $_.createTime } -Descending | Select-Object -First 1
                    if ($newest) { $lastCommentTs = Get-EpochSeconds $newest.createTime }
                }
            }
            $t | Add-Member -NotePropertyName 'lastCommentTime' -NotePropertyValue $lastCommentTs -Force
        }
        Write-Progress -Activity 'Enriching tickets' -Completed
        Write-Host '  Done.' -ForegroundColor Green
    }

    # Build and save
    Write-Host 'Building HTML report...' -ForegroundColor Cyan
    $html = Build-HTMLReport -Tickets $allTickets -BoardMap $boardMap -HostName $script:Instance -Generated (Get-Date)
    [System.IO.File]::WriteAllText($OutputPath, $html, (New-Object System.Text.UTF8Encoding($false)))
    Write-Host "`n[OK] Report saved to: $OutputPath" -ForegroundColor Green

    if (-not $NoOpen) { Open-Report -Path $OutputPath }
}
catch {
    Write-Host "`n[ERROR] $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
finally {
    $script:ClientSecret = $null
    $script:Token = $null
}
