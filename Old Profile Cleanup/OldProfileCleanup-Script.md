```powershell
<#
.SYNOPSIS
    Removes local Windows user profiles that have not been used in a set number of days.

.DESCRIPTION
    Uses Win32_UserProfile to find non-system profiles whose LastUseTime is older than
    the threshold, skips loaded profiles and anything on the exclusion list, and deletes
    the rest. Supports -WhatIf for a dry run.

    Must run elevated (Administrator or SYSTEM).

.PARAMETER InactiveDays
    Profiles unused for more than this many days are removed. Default: 90.

.PARAMETER ExcludeProfiles
    Profile folder names to skip. Wildcards allowed (e.g. 'svc_*').

.EXAMPLE
    .\OldProfileCleanup.ps1 -WhatIf
    Preview which profiles would be deleted without removing anything.

.EXAMPLE
    .\OldProfileCleanup.ps1 -InactiveDays 120 -ExcludeProfiles 'Administrator','svc_*'
#>

[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
param(
    [int]$InactiveDays = 90,
    [string[]]$ExcludeProfiles = @('Administrator', 'Default', 'Public')
)

# Require elevation
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
           ).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Error 'This script must be run as Administrator or SYSTEM.'
    exit 1
}

$thresholdDate = (Get-Date).AddDays(-$InactiveDays)
Write-Output "Removing profiles not used since $thresholdDate ($InactiveDays days). Excluding: $($ExcludeProfiles -join ', ')"

# Non-system profiles only
$userProfiles = Get-CimInstance -ClassName Win32_UserProfile |
    Where-Object { -not $_.Special }

$removed = 0
$skipped = 0

foreach ($userProfile in $userProfiles) {
    $profileName = Split-Path -Path $userProfile.LocalPath -Leaf

    # Skip excluded profiles
    $isExcluded = $false
    foreach ($pattern in $ExcludeProfiles) {
        if ($profileName -like $pattern) { $isExcluded = $true; break }
    }
    if ($isExcluded) {
        Write-Output "Skipping excluded profile: $($userProfile.LocalPath)"
        $skipped++
        continue
    }

    # Get-CimInstance already returns LastUseTime as [datetime]; skip if missing
    $lastUseTime = $userProfile.LastUseTime
    if (-not $lastUseTime) {
        Write-Warning "No LastUseTime for $($userProfile.LocalPath); skipping."
        $skipped++
        continue
    }

    if ($lastUseTime -ge $thresholdDate) { continue }

    if ($userProfile.Loaded) {
        Write-Warning "Profile $($userProfile.LocalPath) is currently in use; skipping."
        $skipped++
        continue
    }

    if ($PSCmdlet.ShouldProcess($userProfile.LocalPath, "Delete profile (last used $lastUseTime)")) {
        try {
            Remove-CimInstance -InputObject $userProfile -ErrorAction Stop
            Write-Output "Deleted profile: $($userProfile.LocalPath) (last used $lastUseTime)"
            $removed++
        }
        catch {
            Write-Warning "Failed to delete $($userProfile.LocalPath): $($_.Exception.Message)"
        }
    }
}

Write-Output "Done. Removed: $removed | Skipped: $skipped"
```
