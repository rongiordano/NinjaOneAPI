# Clear-BrowserCache.ps1

Clears Google Chrome and Microsoft Edge browser data for one or all local user profiles. By default it removes **cache only**. Cookies, history and session data are opt-in.

**Version:** 2.0
**Requires:** Windows PowerShell 5.1 or later
**Platform:** Windows

---

## What it does

1. Detects whether Chrome or Edge is running and, if so, closes it (after confirmation, or immediately with `-Force`).
2. Builds a list of user profiles to process:
   - The current user, always.
   - All other local users, if running as Administrator and `-CurrentUserOnly` is not set.
3. For each user, finds every Chrome and Edge browser profile (`Default`, `Profile 1`, `Profile 2`, ...) and removes the selected data.
4. Reports what was cleared and what could not be removed, then exits with a status code.

The script has no external dependencies. It makes no network or API calls and uses no credentials or tenant-specific values, so it can be run on any Windows machine as is.

---

## Parameters

| Parameter | Type | Description |
|---|---|---|
| `-IncludeCookies` | Switch | Also delete cookies. Signs the user out of websites. |
| `-IncludeHistory` | Switch | Also delete browsing history. |
| `-IncludeSessions` | Switch | Also delete saved session data (tab-restore data). |
| `-CurrentUserOnly` | Switch | Only process the current user, even when run as Administrator. Also limits browser closing to processes in the current session. |
| `-Force` | Switch | Close running browsers without prompting. Required for non-interactive runs. |
| `-LogPath` | String | Path for an optional transcript log file (appended if it exists). |
| `-WhatIf` | Switch | Dry run. Shows what would be deleted without deleting or closing anything. |

---

## Examples

Clear cache only for the current user (prompts if a browser is running):

```powershell
.\Clear-BrowserCache.ps1
```

Preview what would be removed, without changing anything:

```powershell
.\Clear-BrowserCache.ps1 -WhatIf
```

Clear cache, cookies and history, closing browsers without prompting:

```powershell
.\Clear-BrowserCache.ps1 -IncludeCookies -IncludeHistory -Force
```

Clear cache for **all** local users (run from an elevated PowerShell), with a log:

```powershell
.\Clear-BrowserCache.ps1 -Force -LogPath C:\Windows\Temp\BrowserClean.log
```

Clear only the signed-in user's data when running as Administrator:

```powershell
.\Clear-BrowserCache.ps1 -CurrentUserOnly -Force
```

---

## What gets removed

Paths are relative to each browser's `User Data` folder:

- Chrome: `%LOCALAPPDATA%\Google\Chrome\User Data`
- Edge: `%LOCALAPPDATA%\Microsoft\Edge\User Data`

| Data | Location | Removed when |
|---|---|---|
| Cache | `<profile>\Cache\Cache_Data` | Always |
| Code cache | `<profile>\Code Cache` | Always |
| GPU cache | `<profile>\GPUCache` | Always |
| Media cache | `<profile>\Media Cache` | Always |
| Shader caches | `ShaderCache`, `GrShaderCache` (shared, not per profile) | Always |
| Cookies | `<profile>\Network\Cookies` and `-journal`; legacy `<profile>\Cookies` and `-journal` | `-IncludeCookies` |
| History | `<profile>\History` and `History-journal` | `-IncludeHistory` |
| Sessions | `<profile>\Sessions` | `-IncludeSessions` |

Not touched: saved passwords, bookmarks, extensions, autofill data, and settings.

---

## Behavior notes

### Closing browsers
- **Interactive:** if Chrome or Edge is running, the script asks `Continue? (y/N)` before closing it. Answering anything other than `y` or `yes` cancels with no changes (exit code 2).
- **Non-interactive** (RMM, scheduled task, `-NonInteractive`): the script refuses to continue unless `-Force` is given (exit code 2). This prevents silently killing a user's browser.
- With `-Force`, browsers are force-closed, so unsaved form data and tabs may be lost.
- Without `-CurrentUserOnly`, **all** Chrome/Edge processes on the machine are closed, including those in other users' sessions (for example on RDS/terminal servers). Use `-CurrentUserOnly` to limit this to your own session.
- After closing, the script waits (up to 10 seconds) for the processes to exit so file locks are released.

### Running as Administrator vs. standard user
- **Standard user:** only the current user's data is cleared.
- **Administrator:** all local user profiles listed in the registry are processed, unless `-CurrentUserOnly` is set.
- The SYSTEM, LocalService and NetworkService profiles are always skipped.

### Reporting
After each delete, the script re-checks the folder:
- **Cleared:** everything was removed.
- **Partially cleared:** some items remain, typically because a file is locked by a process that did not exit. This counts as a failure and sets exit code 1.
- **Already empty:** nothing to do.

Counts shown are top-level items in each folder, not total files.

---

## Exit codes

| Code | Meaning |
|---|---|
| `0` | Completed successfully. |
| `1` | Completed, but some items could not be removed (for example locked files). |
| `2` | Not run: a browser was running and the script could not or was not permitted to close it (non-interactive without `-Force`, or the user answered No). |

---

## Running through an RMM

Use `-Force` so the script never waits on a prompt, and `-LogPath` so you have a record of the run. Run it in a context with administrator or SYSTEM rights if you want all users processed.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Clear-BrowserCache.ps1 -Force -LogPath C:\Windows\Temp\BrowserClean.log
```

**SYSTEM context:** the script runs fine as SYSTEM and processes every real user profile in the registry (the SYSTEM profile itself is skipped). `-CurrentUserOnly` is not useful in that context, since SYSTEM has no browser profile of its own.

**Exit code handling:** most RMM platforms treat any non-zero exit code as a failed script. Exit code 1 means a partial clear, usually due to a locked file, so a re-run after the user closes the browser normally resolves it.

---

## Troubleshooting

| Symptom | Likely cause / fix |
|---|---|
| "Running scripts is disabled on this system" | Execution policy. Use `-ExecutionPolicy Bypass` on the command line, or `Set-ExecutionPolicy -Scope Process Bypass`. |
| Exit code 2 and message about `-Force` | A browser is running and the session is non-interactive. Add `-Force`. |
| "Partially cleared" for a cache folder | A process still holds files. Make sure no Chrome/Edge background processes remain, then re-run. |
| Other users' data was not cleared | The script was not run as Administrator, or `-CurrentUserOnly` was set. |
| Cookies still present after the run | `-IncludeCookies` was not specified. Cookies are never removed by default. |
| Nothing found for a user | That user has no Chrome or Edge `User Data` folder. |

---

## Safety recommendations

- Run with `-WhatIf` first on any new machine or environment.
- Tell users before running with `-IncludeCookies`: it signs them out of everything, including SSO sessions.
- Be careful using `-Force` on shared or multi-session machines without `-CurrentUserOnly`.

---

## Changelog

### v2.0
- Cookies, history and sessions are now opt-in (previously all enabled by default).
- Added `-WhatIf` support, `-Force`, `-CurrentUserOnly` and `-LogPath`.
- Added confirmation before closing browsers; non-interactive runs now require `-Force`.
- Fixed cookie path: Chrome/Edge 96+ store cookies in `Network\Cookies`.
- Added journal files and the shared `ShaderCache` and `GrShaderCache` folders.
- Delete results are verified; locked files are reported instead of shown as success.
- Waits for browser processes to exit instead of a fixed sleep.
- Uses `-LiteralPath` for all file operations.
- Expands environment variables in registry profile paths and skips the SYSTEM profile.
- Removed `Clear-Host` (failed in non-interactive sessions).
- Output is plain ASCII to avoid encoding problems in Windows PowerShell 5.1.
- Added exit codes (0, 1, 2).

### v1.0
- Initial version.
