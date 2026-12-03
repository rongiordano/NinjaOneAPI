# Get-PawnIoHardwareData

Collects motherboard, CPU, GPU, and storage sensor readings from a Windows device using the PawnIO driver and LibreHardwareMonitorLib, then writes a formatted HTML summary to a NinjaOne WYSIWYG device custom field.

## Contents

- [What it reports](#what-it-reports)
- [Requirements](#requirements)
- [Setup in NinjaOne](#setup-in-ninjaone)
- [Parameters and script variables](#parameters-and-script-variables)
- [Usage examples](#usage-examples)
- [How it works](#how-it-works)
- [Output](#output)
- [Sensors that are intentionally excluded](#sensors-that-are-intentionally-excluded)
- [Exit codes](#exit-codes)
- [Security and deployment considerations](#security-and-deployment-considerations)
- [Troubleshooting](#troubleshooting)
- [Limitations](#limitations)

## What it reports

Where the hardware exposes them:

| Category | Readings |
|---|---|
| Motherboard | Fan speeds (RPM), voltages (V), onboard temperatures (°C) |
| CPU | Core and package temperatures (°C), clock speeds (MHz), CPU Total and CPU Core Max load (%) |
| GPU | Fan speeds (RPM), core and memory temperatures (°C) |
| Storage | Current drive temperatures (°C) |

Categories and reading types with nothing detected are left out of the output rather than padded with placeholder values.

## Requirements

- **OS / shell:** Windows with PowerShell 5.1 or newer.
- **Privileges:** SYSTEM or local Administrator (NinjaOne automation runs as SYSTEM by default).
- **Hardware:** Physical machines only. Virtual machines are detected and the script exits with code 1.
- **Network (first run only):** Outbound HTTPS to:
  - `github.com` and `objects.githubusercontent.com` (PawnIO installer and LibreHardwareMonitor zip)
  - `api.github.com` (latest release lookup)

  After the first successful run, LibreHardwareMonitorLib is cached locally. PawnIO is downloaded only if it is not already installed.
- **NinjaOne agent cmdlets:** `Set-NinjaProperty` (or the legacy `Ninja-Property-Set`) for the custom field write. These exist only when the script runs through the NinjaOne agent. Outside the agent, use `-OutputOnly`.

## Setup in NinjaOne

### 1. Create the custom field

Administration > Devices > Global Custom Fields (or Role Custom Fields)

| Setting | Value |
|---|---|
| Type | WYSIWYG |
| Name | `pawnIoHardwareData` (or any name you prefer, see below) |
| Automation permission | Read/Write |

Notes:

- The script needs the field's **Name** (the API/script name), not its display label.
- Automation write permission is required, otherwise the write fails.
- If you use a role custom field, make sure the field is added to the role of the devices you are targeting.
- If you choose a different name, pass it with `-CustomFieldName` or the `customFieldName` script variable.

### 2. Add the script

Administration > Library > Automation > Add > New Script

| Setting | Value |
|---|---|
| Language | PowerShell |
| Operating system | Windows |
| Run as | System |

Paste the contents of `Get-PawnIoHardwareData.ps1`.

Optionally add script variables (see next section) so the field name can be set per policy or per run without editing the script.

### 3. Run or schedule it

Run it against a device, or attach it to a scheduled task or automation policy. Open the device's custom fields afterward to see the formatted output. Refreshing on a schedule (for example daily) keeps the data current, since each run overwrites the field.

## Parameters and script variables

| Parameter | Script variable (env var) | Default | Description |
|---|---|---|---|
| `-CustomFieldName` | `customFieldName` | `pawnIoHardwareData` | Name of the WYSIWYG custom field to write |
| `-OutputOnly` | `outputOnly` (checkbox) | off | Read and print only. Does not write to any custom field |

Resolution order for the field name: command-line parameter, then the `customFieldName` environment variable (which is how NinjaOne passes script variables), then the default.

`outputOnly` is treated as enabled when the value is `true`, `1`, or `yes`.

The field name cannot contain whitespace. If it does, the script exits with code 1 and a message.

## Usage examples

Run with defaults (writes to `pawnIoHardwareData`):

```powershell
.\Get-PawnIoHardwareData.ps1
```

Write to a differently named field:

```powershell
.\Get-PawnIoHardwareData.ps1 -CustomFieldName 'hardwareSensors'
```

Test without touching NinjaOne (elevated PowerShell, any Windows machine):

```powershell
.\Get-PawnIoHardwareData.ps1 -OutputOnly
```

Using NinjaOne script variables (configured on the script in the automation library):

| Variable name | Type | Example value |
|---|---|---|
| `customFieldName` | String/Text | `hardwareSensors` |
| `outputOnly` | Checkbox | unchecked for normal runs, checked for test runs |

## How it works

1. **VM check.** If the system model or manufacturer indicates a virtual machine, the script prints a message and exits with code 1.
2. **PawnIO driver.** If the `PawnIO` service is missing, the installer is downloaded from GitHub and run silently. LibreHardwareMonitor 0.9.5 and later needs PawnIO to read most sensors (it replaced the older WinRing0 driver). Without it the library loads but returns no readable sensors.
3. **LibreHardwareMonitorLib.** On first run, the latest classic .NET Framework build is downloaded and extracted to `C:\ProgramData\LibreHardwareMonitorLib`. Later runs reuse the cached copy. The DLL is loaded directly and sensors are read in-process for that single run, so no background service is needed. (Running the LibreHardwareMonitor GUI app as a service is unreliable because it uses a tray icon that does not run headless in Session 0.)
4. **WMI fallback.** If the direct read returns nothing, the script tries an already-running `root\LibreHardwareMonitor` or `root\OpenHardwareMonitor` WMI namespace. Hardware type is inferred from each sensor's identifier path.
5. **HTML report.** Readings are grouped by hardware category with a bulleted list per reading type. If the output ever approaches the field's size limit, whole sections are dropped (never mid-tag) and a note is added.
6. **Write.** The HTML is written with `Set-NinjaProperty -Type WYSIWYG`, falling back to `Ninja-Property-Set`. With `-OutputOnly`, this step is skipped.

## Output

The script prints its progress and the generated HTML to the script output. The custom field renders something like:

```
Motherboard
  Fan Speeds (RPM)
    • CPU Fan: 1180
    • System Fan #1: 920
  Voltages (V)
    • +12V: 12.096
    • +5V: 5.040
  Temperatures (°C)
    • System: 34.0

CPU
  Temperatures (°C)
    • CPU Package: 47.0
    • Core Max: 51.0
  Clock Speeds (MHz)
    • CPU Core #1: 3590
  Load (%)
    • CPU Total: 6.3
    • CPU Core Max: 18.0

GPU
  Temperatures (°C)
    • GPU Core: 41.0

Storage
  Temperatures (°C)
    • Temperature: 38.0
```

The values above are illustrative. Actual sensor names and values depend on the hardware.

## Sensors that are intentionally excluded

To keep the output readable, these are dropped:

- **CPU "Distance to TjMax"**: headroom to the throttle point, not a temperature.
- **Per-thread CPU load**: only CPU Total and CPU Core Max are kept.
- **Storage Warning / Critical Temperature**: static configured limits, not live readings.

## Exit codes

| Code | Meaning |
|---|---|
| 0 | Sensors read and, unless `-OutputOnly` was used, the custom field was updated |
| 1 | Virtual machine, no readable sensors, invalid field name, or the custom field write failed |

## Security and deployment considerations

- **Kernel driver.** PawnIO is a kernel driver installed silently by this script. Review and approve it for your environment before wide deployment.
- **EDR and AV.** Endpoint security tools may flag or block the PawnIO driver or LibreHardwareMonitor. Add allowlist entries as needed and test on a pilot group first.
- **"Latest" downloads.** Both downloads use the latest GitHub release. An upstream change (renamed asset, new installer flags) could break the script later. For predictable behavior, host the PawnIO installer and the LibreHardwareMonitor zip internally and point the two download steps in the script at your own location.
- **GitHub rate limits.** Unauthenticated GitHub API calls are limited to 60 per hour per public IP. Many devices behind one NAT doing a first run at the same time can hit this. Stagger the rollout, or host the files internally.
- **No credentials.** The script contains no API keys, tokens, tenant URLs, or device IDs, and does not call the NinjaOne REST API. It only uses the local agent's custom field cmdlets.

## Troubleshooting

| Symptom | Likely cause and fix |
|---|---|
| "This appears to be a virtual machine" | Expected on VMs. There are no physical sensors to read |
| "Could not read any ... sensors" | Hardware or vendor does not expose readable sensors, PawnIO failed to install, or an EDR blocked the driver. Check the PawnIO lines earlier in the output |
| "PawnIO installer ran ... but the PawnIO service was not found" | Installer was blocked or failed. Check EDR and application control, then run the installer manually to see its error |
| "PawnIO install check/install failed" with a web error | No outbound access to GitHub. Allow the hosts listed under Requirements, or host the installer internally |
| "Direct LibreHardwareMonitorLib read failed" with LoaderException lines | Wrong or incompatible LibreHardwareMonitor build, or a missing dependency DLL. Delete `C:\ProgramData\LibreHardwareMonitorLib` and re-run to re-download |
| API rate limit error on the release lookup | GitHub's 60/hour unauthenticated limit. Wait, stagger runs, or host files internally |
| "Neither Set-NinjaProperty nor Ninja-Property-Set is available" | Script was run outside the NinjaOne agent. Run it through NinjaOne, or use `-OutputOnly` |
| "Failed to write to Ninja custom field" | Field name is wrong (use the Name, not the label), the field does not exist, it is not WYSIWYG, it lacks automation write permission, or it is not on the device's role |
| HTML tags appear as raw text in the field | The field is not a WYSIWYG type |
| "Invalid custom field name" | The name contains whitespace. Use the field's Name, not its display label |

To clear the cached library and force a fresh download:

```powershell
Remove-Item -Path 'C:\ProgramData\LibreHardwareMonitorLib' -Recurse -Force
```

## Limitations

- Sensor coverage varies by motherboard, GPU, and drive vendor. Some OEM boards and NVMe controllers expose nothing LibreHardwareMonitor can read.
- Each run is a point-in-time snapshot, not a history. The field is overwritten on every run.
- The script targets Windows PowerShell 5.1 and the .NET Framework build of LibreHardwareMonitorLib.
- The WMI fallback only works if LibreHardwareMonitor or OpenHardwareMonitor is already running on the device.
