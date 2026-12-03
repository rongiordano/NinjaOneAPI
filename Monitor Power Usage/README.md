# Monitor-PowerUsage.ps1

Reads CPU voltage and package power from a Windows device and writes the result to a NinjaOne device custom field named `powerUsage`.

Example value written to the field:

```
Voltage: 1.152 V | Power: 15.4 W (Read directly via LibreHardwareMonitorLib.)
```

---

## Requirements

| Requirement | Details |
|---|---|
| Platform | Windows, physical hardware (VMs are skipped) |
| Run context | NinjaOne automation via the RMM agent (runs as SYSTEM). `Ninja-Property-Set` is only available when run through the agent. |
| PowerShell | Windows PowerShell 5.1 (the default for NinjaOne scripts) |
| Network | Outbound HTTPS to `github.com`, `api.github.com`, and GitHub release asset hosts (on first run only; see below) |
| Custom field | A device custom field named `powerUsage` (see setup) |

---

## NinjaOne setup

1. **Create the custom field**
   - Go to Administration > Devices > Role Custom Fields (or Global Custom Fields).
   - Name: `powerUsage` (the field name is case-sensitive in scripts).
   - Type: **Text** (the script writes a string).
   - Scripts permission: **Write** (or Read/Write).
   - If using a role field, make sure the target devices have that role assigned.
2. **Add the script**
   - Administration > Library > Automation > New Script.
   - Language: PowerShell. Operating system: Windows. Run As: **System**.
   - Paste the contents of `Monitor-PowerUsage.ps1`.
3. **Run or schedule it**
   - Run it ad hoc on a device to test, or add it to a scheduled task or policy for recurring updates.

---

## How it works

The script tries each method in order and stops at the first one that returns a reading.

1. **VM check.** If the model or manufacturer indicates a virtual machine, it exits with code 1 because there is no physical sensor.
2. **PawnIO driver install.** If the `PawnIO` service is not present, the script downloads and silently installs it. Since LibreHardwareMonitor 0.9.5, PawnIO is required to read most CPU voltage and power sensors (it replaced WinRing0).
3. **Primary: LibreHardwareMonitorLib (in-process).**
   - Downloads the latest `LibreHardwareMonitor.zip` release from GitHub on first run and extracts it to `C:\ProgramData\LibreHardwareMonitorLib`. Later runs reuse the cached copy.
   - Loads the DLL, opens the CPU and motherboard sensors, and reads the CPU Core/VCore voltage and CPU Package power.
   - No background service is needed. (Wrapping the GUI app as a service is unreliable in Session 0, so the library is called directly.)
4. **Fallback: existing WMI namespace.** Reads `root\LibreHardwareMonitor` or `root\OpenHardwareMonitor` if either is already running on the device.
5. **Fallback: battery (laptops only).** Reads battery voltage and, if discharging, an approximate discharge rate from `root\WMI` `BatteryStatus`. This is not whole-system draw, and the note in the output says so.
6. **No data.** If nothing can be read, the script prints a message and exits with code 1. It does not invent a value.
7. **Write to NinjaOne.** Formats the result and calls `Ninja-Property-Set powerUsage <text>`.

---

## Output and exit codes

| Exit code | Meaning |
|---|---|
| `0` | A reading was obtained and the custom field was updated |
| `1` | VM detected, no voltage/power could be determined, or the custom field write failed |

The result string format is:

```
Voltage: <value> V | Power: <value> W (<method note>)
```

Either value shows `N/A` if only one of the two could be read.

---

## Configuration

| Variable | Default | Purpose |
|---|---|---|
| `$customFieldName` | `powerUsage` | NinjaOne custom field to write to |
| `$libDir` | `C:\ProgramData\LibreHardwareMonitorLib` | Cache location for LibreHardwareMonitor |

To make the field name configurable from the NinjaOne UI, define a script variable and replace the hardcoded value:

```powershell
$customFieldName = if ($env:customFieldName) { $env:customFieldName } else { 'powerUsage' }
```

---

## Security and compatibility considerations

- **Kernel driver install.** The script silently installs PawnIO, a kernel driver. EDR and security tools (CrowdStrike, Defender for Endpoint, etc.) may flag or block it. Pre-approve or deploy PawnIO separately where policy requires it.
- **Unpinned downloads.** Both PawnIO and LibreHardwareMonitor are pulled from `releases/latest`. Upstream changes to asset names or packaging can break the script. Pin specific versions for production use.
- **GitHub API rate limit.** Unauthenticated requests are limited to 60 per hour per IP. Only the first run on each device calls the API, but mass first runs behind one NAT can hit the limit.
- **.NET build selection.** The script deliberately uses the classic .NET Framework build of LibreHardwareMonitor. The `.NET <version>` builds cannot load in Windows PowerShell 5.1.
- **Desktops and servers.** Without readable LHM sensors and without a battery, Windows has no OS-level way to report CPU power draw. These devices will exit 1.
- **Licensing.** LibreHardwareMonitor is MPL 2.0, and PawnIO has its own license. Review both if you redistribute them.

---

## Troubleshooting

| Symptom | Likely cause / fix |
|---|---|
| `Failed to write to Ninja custom field` | Field doesn't exist, wrong type, scripts permission not set to Write, or role not assigned to the device |
| `Ninja-Property-Set` not recognized | Script run outside the NinjaOne agent (for example, from a local PowerShell window) |
| `This appears to be a virtual machine` | Expected on VMs; no physical sensors exist |
| `LibreHardwareMonitorLib loaded but reported no voltage/power sensors` | PawnIO missing or blocked by security software, or the CPU/board isn't supported |
| `PawnIO installer ran ... but the PawnIO service was not found` | Install blocked by EDR/policy, or a reboot is needed; install PawnIO manually |
| `Direct LibreHardwareMonitorLib read failed` with `LoaderException` lines | Wrong .NET build or blocked dependency DLLs. Delete `C:\ProgramData\LibreHardwareMonitorLib` and re-run |
| Download errors | Outbound access to GitHub is blocked or rate-limited |

To force a clean re-download, delete the cache folder:

```powershell
Remove-Item -Path 'C:\ProgramData\LibreHardwareMonitorLib' -Recurse -Force
```

---

## Notes

- No API keys, tokens, tenant URLs, or organization-specific IDs are used. The script authenticates through the local NinjaOne agent only.
- Sensor availability varies by CPU and motherboard, so the voltage reading can be a different rail on some boards. The script prefers sensors named `CPU Core`, `VCore`, or `Core #1` and falls back to the first voltage sensor found.
