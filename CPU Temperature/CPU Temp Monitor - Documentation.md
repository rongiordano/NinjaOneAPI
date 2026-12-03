# CPU Temp Monitor (NinjaOne)

PowerShell script that reads the CPU temperature on a Windows device and writes it to a NinjaOne device custom field named `cpuTemperature`.

## Overview

| Item | Detail |
|---|---|
| Script file | `CPU Temp Monitor.ps1` |
| Platform | Windows (PowerShell 5.1 compatible) |
| Run context | SYSTEM / Administrator (NinjaOne default) |
| Output | Text value such as `54.0°C` written to custom field `cpuTemperature` |
| Credentials / API keys | None required |
| Exit codes | `0` success, `1` failure (see below) |

## How It Works

The script tries several methods in order and stops at the first one that returns a temperature.

1. **VM check.** If the device is a virtual machine (VMware, Hyper-V, KVM, Xen, QEMU, VirtualBox, Bochs), the script exits with code 1 immediately because there is no physical sensor.
2. **PawnIO driver install.** Since LibreHardwareMonitor 0.9.5, reading most sensors requires the PawnIO kernel driver. If the `PawnIO` service is not present, the script downloads the installer from GitHub and installs it silently. This step is idempotent.
3. **LibreHardwareMonitorLib (primary method).** The script downloads the latest classic .NET Framework build of LibreHardwareMonitor from GitHub once, caches it in `C:\ProgramData\LibreHardwareMonitorLib`, loads the DLL in-process, and reads the CPU package temperature sensor (`Package`, `Tctl` or `Tdie`, otherwise the first CPU temperature sensor). No background service is needed, which avoids the Session 0 / tray icon problems of running the LibreHardwareMonitor GUI as a service.
4. **Fallback: existing WMI namespace.** Reads `root\LibreHardwareMonitor` or `root\OpenHardwareMonitor` if either is already running on the device.
5. **Fallback: ACPI thermal zone.** Reads `MSAcpi_ThermalZoneTemperature` (least reliable for true CPU temperature).
6. **Fallback: performance counter.** Reads `Win32_PerfFormattedData_Counters_ThermalZoneInformation`.
7. **Write to NinjaOne.** The result is formatted as `<value>°C` and written with `Ninja-Property-Set`.

## Prerequisites

### NinjaOne

- Create a **device custom field** named exactly `cpuTemperature` (case-sensitive).
  - Type: Text (the value is written as a string such as `54.0°C`).
  - Automation permission: **Write** for Scripts, at minimum.
  - Make sure the field's scope covers the device roles/types you will run this on.
- Run the script through **Administration > Library > Automation** (or as a scheduled task / policy automation) so the agent injects `Ninja-Property-Set`. Running it directly in a local PowerShell window will fail at the final step.

### Endpoint

- Windows, with the NinjaOne agent installed.
- Outbound HTTPS access to:
  - `github.com`
  - `api.github.com`
  - GitHub release download hosts (for example `objects.githubusercontent.com`)
- Local admin / SYSTEM rights to install a driver and write to `C:\ProgramData`.

## Setup

1. Create the `cpuTemperature` custom field as described above.
2. Add the script to **Administration > Library > Automation** as a PowerShell script for Windows, running as System.
3. Test on one physical device and review the activity output.
4. Schedule it (for example every 15 to 60 minutes) via a policy scheduled automation.
5. Optionally add a condition or alert on the custom field value.

## Expected Output

```
PawnIO driver not found - installing silently...
PawnIO installed successfully (installer exit code 0).
LibreHardwareMonitorLib not cached yet - downloading latest release...
LibreHardwareMonitorLib cached at C:\ProgramData\LibreHardwareMonitorLib\LibreHardwareMonitorLib.dll.
Read CPU temperature directly via LibreHardwareMonitorLib.
CPU temperature: 54.0°C
Custom field 'cpuTemperature' updated successfully.
```

Subsequent runs skip the PawnIO install and download steps.

## Exit Codes

| Code | Meaning |
|---|---|
| `0` | Temperature read and custom field updated |
| `1` | Device is a VM, no method returned a temperature, or writing to the custom field failed |

VMs will appear as script failures in activity logs by design.

## Troubleshooting

| Symptom | Likely cause / fix |
|---|---|
| `Failed to write to Ninja custom field` | Field name is wrong or missing, wrong type, or the automation permission is not set to Write. |
| `This appears to be a virtual machine` | Expected on VMs. Exclude VMs from the policy or filter by device role. |
| `LibreHardwareMonitorLib loaded but reported no CPU temperature sensor` | PawnIO is not installed or not loaded, or the hardware is unsupported. Check for the `PawnIO` service and reboot if the driver was just installed. |
| Download failures (GitHub) | Firewall, proxy or SSL inspection is blocking GitHub. Allow the hosts above or host the files internally. |
| `ReflectionTypeLoadException` on `Add-Type` | A .NET (non-Framework) build was downloaded. The script selects `LibreHardwareMonitor.zip`, so check that GitHub asset names have not changed. |
| Temperature looks wrong or static | The script fell back to ACPI thermal zone data, which is often a motherboard zone rather than the CPU. Fix the primary method. |
| Driver blocked or flagged | EDR/antivirus (for example CrowdStrike) may flag the PawnIO kernel driver. Add an exclusion or approval for it. |

## Security and Operational Notes

- **Installs a kernel driver (PawnIO)** on every device where it runs. Get approval from your security team before broad deployment.
- **Downloads unpinned `latest` releases** from GitHub for both PawnIO and LibreHardwareMonitor. A future release could change behavior or asset names. For production use, pin to a tested version or host the files internally and verify hashes.
- Cached files live in `C:\ProgramData\LibreHardwareMonitorLib`. To force a fresh download, delete that folder.
- To remove PawnIO, uninstall it from Apps & Features or use its own uninstaller.

## Customization

- **Different custom field name:** change `$customFieldName` at the top of the script (or convert it to a script parameter or Ninja script variable).
- **Fahrenheit:** convert `$tempCelsius` before formatting and change the unit suffix.
- **Pin versions:** replace the `releases/latest` calls with a specific release URL.

## Limitations

- Windows only.
- Physical hardware only (VMs are skipped).
- Some CPUs, laptops and boards do not expose a usable sensor even with PawnIO.
- Reads a single value (the CPU package temperature, or the first CPU temperature sensor as a fallback), not per-core values.
