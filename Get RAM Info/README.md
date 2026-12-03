# Get-RAMInfo.ps1

A PowerShell script for NinjaOne that inventories the physical RAM modules on a Windows device and writes the results to a WYSIWYG device custom field as a formatted HTML table.

## What it does

For each installed memory module, the script collects:

| Column | Source |
|---|---|
| Slot | `DeviceLocator` |
| Vendor | `Manufacturer`, with a part-number prefix fallback |
| Part Number | `PartNumber` |
| Capacity | `Capacity`, converted to GB |
| Type | `SMBIOSMemoryType`, mapped to DDR generation |
| Speed | `Speed`, in MHz |

It also calculates the total installed RAM and module count, then builds an HTML table (dark header row, compact styling) and saves it to the `memoryinfo` custom field using `ninja-property-set`.

## Requirements

### NinjaOne

- **Device custom field** named `memoryinfo`
  - Type: **WYSIWYG**
  - Scripts permission: **Write** (Automation access), otherwise the write will fail
- Script must run **through the NinjaOne agent** (as an automation or scheduled script). The `ninja-property-set` command only exists in the agent's script context.

### System

- Windows with PowerShell 3.0 or later (`Get-CimInstance`)
- Run as **SYSTEM** or administrator (the NinjaOne default) so WMI returns full memory details

### Not required

No API keys, client IDs/secrets, instance URLs, or org/device IDs. The script is not tied to any specific NinjaOne environment and can be used as is anywhere the custom field exists.

## Setup

1. In NinjaOne, go to **Administration > Devices > Role Custom Fields** (or **Global Custom Fields**) and create a field:
   - Label: `Memory Info`
   - Name: `memoryinfo`
   - Type: `WYSIWYG`
   - Scripts: `Write`
2. Make sure the field is applied to the device role(s) you want to inventory.
3. Add `Get-RAMInfo.ps1` to **Administration > Library > Automation** as a PowerShell script for Windows.
4. Run it on a device, or schedule it, for example weekly.
5. Open the device and check the `memoryinfo` field on its Details tab.

## How it works

1. **Type map**: `$memTypeMap` translates numeric SMBIOS memory type codes into readable names.

   | Code | Type |
   |---|---|
   | 20 | DDR |
   | 21 | DDR2 |
   | 24 | DDR3 |
   | 26 | DDR4 |
   | 34 | DDR5 |

   Unmapped codes display as `DDR?`.

2. **Vendor lookup** (`Get-Vendor`): Uses the `Manufacturer` string if it looks like a real name. If WMI returns a raw hex string (for example `80AD000080AD`) or a blank value, it falls back to matching the part number prefix against `$vendorPrefixMap`. If nothing matches, the vendor is `Unknown`.

   | Prefix | Vendor |
   |---|---|
   | HM | SK Hynix |
   | M3, K4 | Samsung |
   | MT | Micron |
   | CT | Crucial |
   | KHX | Kingston (HyperX) |
   | KVR | Kingston |
   | CMK, CMW | Corsair |

3. **Collection**: `Get-CimInstance Win32_PhysicalMemory` returns one object per installed module.
4. **HTML build**: Each module becomes a table row, followed by a bold total line.
5. **Write**: `ninja-property-set memoryinfo $html` stores the HTML in the custom field.

## Example output

The field renders a table like this:

| Slot | Vendor | Part Number | Capacity | Type | Speed |
|---|---|---|---|---|---|
| DIMM A1 | SK Hynix | HMA82GS6CJR8N-VK | 16 GB | DDR4 | 2666 MHz |
| DIMM B1 | SK Hynix | HMA82GS6CJR8N-VK | 16 GB | DDR4 | 2666 MHz |

**Total: 32 GB** across 2 module(s)

## Testing outside NinjaOne

`ninja-property-set` will fail with "command not recognized" in a normal PowerShell session. To test locally, replace the last line with one of:

```powershell
# Print the HTML
Write-Output $html

# Or save it and open it in a browser
$html | Out-File "$env:TEMP\raminfo.html"
Start-Process "$env:TEMP\raminfo.html"
```

## Troubleshooting

| Symptom | Likely cause | Fix |
|---|---|---|
| `ninja-property-set` not recognized | Running outside the NinjaOne agent | Run via NinjaOne automation |
| Field stays empty, no error | Field name mismatch or no Write permission | Confirm the field name is `memoryinfo`, type is WYSIWYG, and Scripts permission is Write |
| Type shows `DDR?` | SMBIOS code not in `$memTypeMap` | Add the code (for example 29 for LPDDR3, 30 for LPDDR4, 35 for LPDDR5) |
| Vendor shows `Unknown` | Garbled manufacturer and unrecognized part-number prefix | Add the prefix to `$vendorPrefixMap` |
| Speed shows 0 MHz or blank | Firmware does not report `Speed` | Use `ConfiguredClockSpeed` instead |
| Virtual machines show odd or empty data | Hypervisors often do not expose real DIMM data | Expected, no fix needed |

## Customizing

- **Add a memory type**: add an entry to `$memTypeMap`, for example `35 = "LPDDR5"`.
- **Add a vendor prefix**: append a `@{ Prefix = "XYZ"; Vendor = "Name" }` entry to `$vendorPrefixMap`.
- **Change the look**: edit the inline `style` attributes in the `$html` here-string.
- **Use a different field**: change `memoryinfo` on the last line.

## Notes

- WYSIWYG fields have a character limit. The table is compact, but systems with many DIMMs produce longer HTML.
- The script is read-only against the system. It only queries WMI and writes to the one custom field.
