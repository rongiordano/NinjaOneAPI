# Reboot-IfUptimeAndIdle.ps1

Reboots a Windows machine when it has gone too long without a restart **and** nobody is actively using it.

## Overview

The script runs two checks, in order:

1. **Uptime:** has the machine been running longer than `-UptimeDays`?
2. **Idle time:** has every user session been idle for at least `-IdleHours`?

If both are true, it schedules a reboot with a warning delay (default 5 minutes). Otherwise it logs why and exits without doing anything.

The script has no external dependencies. It makes no API calls and uses no tokens, URLs, or keys, so it can run on any Windows machine or from any RMM tool.

## Requirements

| Item | Requirement |
|---|---|
| OS | Windows 10/11, Windows Server 2016+ |
| PowerShell | Windows PowerShell 5.1 or PowerShell 7 |
| Permissions | Administrator or SYSTEM (needed to schedule the reboot) |

## Parameters

| Parameter | Required | Type | Range | Description |
|---|---|---|---|---|
| `-UptimeDays` | **Yes** | int | 1-3650 | Days since last boot before a reboot is considered. |
| `-IdleHours` | **Yes** | decimal | 0.1-720 | Hours that every user session must have been idle. Decimals are allowed (`0.5` = 30 minutes). |
| `-WarnSeconds` | No | int | 0-3600 | Delay before the reboot, with a message shown to logged-on users. Default `300`. |
| `-DryRun` | No | switch | | Logs what would happen but does not reboot. |

`-UptimeDays` and `-IdleHours` have no defaults on purpose. If either is missing, the script errors out and exits without rebooting anything. Run interactively, PowerShell prompts for the missing values.

## Usage

```powershell
# Reboot if up more than 14 days and idle more than 3 hours
.\Reboot-IfUptimeAndIdle.ps1 -UptimeDays 14 -IdleHours 3

# Same, with a 10 minute warning
.\Reboot-IfUptimeAndIdle.ps1 -UptimeDays 14 -IdleHours 3 -WarnSeconds 600

# Test without rebooting
.\Reboot-IfUptimeAndIdle.ps1 -UptimeDays 14 -IdleHours 3 -DryRun
```

### Running from NinjaOne

1. Add the script to the script library (PowerShell, Windows).
2. Set it to run as **System**.
3. Put the parameters in the script's parameters field: `-UptimeDays 14 -IdleHours 3`
4. Run it on a test device with `-DryRun` first, then schedule it (for example, weekly) as a policy or scheduled task.

## How it decides

```
Uptime <= UptimeDays?          -> exit, no action
No user sessions?              -> reboot
Any session's idle unknown?    -> exit, no reboot (fail safe)
Any session idle <= IdleHours? -> exit, no reboot
Otherwise                      -> reboot after WarnSeconds
```

### Idle time per session

The script reads idle time for **every** user session (console, RDP, and disconnected) through the Windows Terminal Services API. This is what lets it work under SYSTEM, where the older `GetLastInputInfo` approach doesn't. That call only sees the calling session, so it can't tell whether the real user is active.

- **Active/connected session:** idle time is measured from the last keyboard or mouse input. If there has been no input since logon, it is measured from logon.
- **Disconnected session:** idle time is measured from the moment it disconnected.
- **No user sessions:** treated as safe to reboot.
- **Idle time can't be determined:** the script logs it and does not reboot.

## Example output

```
[2026-12-03 13:45:02] Uptime: 21.4 days (threshold: 14 days)
[2026-12-03 13:45:02] Note: Fast Startup is enabled; uptime may include time the user considered the PC shut down.
[2026-12-03 13:45:03] Session 1 (CONTOSO\jsmith, Active): idle 0.2 hours
[2026-12-03 13:45:03] A user session has been active within 3 hours. No reboot.
```

```
[2026-12-03 02:10:00] Uptime: 21.4 days (threshold: 14 days)
[2026-12-03 02:10:01] Session 2 (CONTOSO\jsmith, Disconnected): idle 9.6 hours
[2026-12-03 02:10:01] Conditions met. Scheduling reboot in 300 seconds.
```

## Exit codes

| Code | Meaning |
|---|---|
| `0` | Finished normally: either rebooted, or a check decided not to. |
| `1` | Error: could not read uptime or session info, could not load the helper, or `shutdown.exe` failed. |

## Notes and limitations

- **Cancelling a pending reboot:** run `shutdown.exe /a` before the delay expires.
- **Forced close:** the reboot uses `/f`, which force-closes applications. Users are warned and the idle check lowers the risk, but unsaved work in an idle session can still be lost.
- **Fast Startup:** on Windows 10/11 with Fast Startup enabled, a normal "Shut down" does not reset uptime. Only a true restart does. A machine can therefore show a long uptime even if the user shuts it down nightly. The script logs a note when Fast Startup is enabled. To avoid the effect, disable Fast Startup by policy.
- **Warning popup:** the message appears for logged-on users, but RMM-launched shutdowns don't always display it on every Windows version. The delay applies either way.
- **Testing:** the script only works on Windows. Start with `-DryRun`. To test the SYSTEM context, use `psexec -s -i powershell.exe` from Sysinternals, or run it from your RMM on a test device.
