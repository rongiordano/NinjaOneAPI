# Installer Analyzer

A PowerShell + WPF utility that inspects an `.exe` or `.msi` file, identifies the technology used to package it, and lists the typical silent install switches for that technology.

- **Script:** `InstallerDetection-fixed.ps1`
- **Original author:** Gavin Stone + OpenAI's ChatGPT (7 October 2024)
- **This revision:** bug fixes, broader detection, confidence reporting (see [Changes from the original](#changes-from-the-original))

---

## Table of contents

1. [Requirements](#requirements)
2. [Usage](#usage)
3. [How detection works](#how-detection-works)
4. [Supported installer types](#supported-installer-types)
5. [Reading the results](#reading-the-results)
6. [Script structure](#script-structure)
7. [Extending the script](#extending-the-script)
8. [Limitations](#limitations)
9. [Troubleshooting](#troubleshooting)
10. [Changes from the original](#changes-from-the-original)

---

## Requirements

| Item | Requirement |
|------|-------------|
| OS | Windows (WPF is Windows-only) |
| PowerShell | Windows PowerShell 5.1 or PowerShell 7+ |
| Threading | STA apartment (the script relaunches itself with `-STA` if needed) |
| Permissions | Read access to the file being analyzed. No admin rights needed. |
| Network | None. Analysis is entirely local. |

---

## Usage

1. Open PowerShell and run the script:

   ```powershell
   .\InstallerDetection-fixed.ps1
   ```

   If execution policy blocks it:

   ```powershell
   powershell.exe -STA -NoProfile -ExecutionPolicy Bypass -File .\InstallerDetection-fixed.ps1
   ```

2. Click **Browse...** and select an installer (`.exe` or `.msi`).
3. Click **Analyze**.
4. Read the result in the text area. Each match shows the installer type, a confidence level, the evidence found, and suggested silent switches.

The tool only **reads** the file. It never executes it.

---

## How detection works

For an `.msi` file the extension alone is enough and the result is returned immediately.

For anything else, the script runs these checks:

1. **Version info.** Reads `ProductName`, `CompanyName`, `FileDescription`, `Comments`, `InternalName`, `OriginalFilename` and `LegalCopyright`, then looks for known keywords (for example, Inno Setup writes "This installation was built with Inno Setup" into `Comments`).
2. **Binary markers.** Reads the first 10 MB and, for larger files, the last 10 MB (installer data often sits in the PE overlay at the end). Each chunk is searched as both ASCII and UTF-16LE text, case-insensitively.
3. **MSI signature at offset 0.** Compares the first 8 bytes against the OLE compound file signature `D0 CF 11 E0 A1 B1 1A E1`.
4. **Embedded MSI.** If the file is not itself an MSI, searches for the same 8-byte signature elsewhere in the scanned data. A hit usually means a `setup.exe` that wraps an MSI.
5. **PE header sanity check.** If the file does not start with `MZ`, a note is added to the output.

### Confidence levels

| Level | Meaning |
|-------|---------|
| **High** | A binary marker was found, or the file is a genuine MSI. |
| **Medium** | Only version-info text matched, or an embedded OLE signature was found. |

---

## Supported installer types

| Installer | Binary markers searched | Suggested silent switches |
|-----------|-------------------------|---------------------------|
| **Inno Setup** | `Inno Setup Setup Data`, `Inno Setup Messages` | `/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP-` (`/SILENT` shows progress only) |
| **NSIS (Nullsoft)** | `Nullsoft Install System`, `NullsoftInst` | `/S` (case-sensitive; if a path is set, `/D=C:\Path` must be the last argument) |
| **InstallShield** | `InstallShield` | `/s /v"/qn /norestart"` (wrapped MSI) or `/s /f1"C:\path\setup.iss"` (InstallScript) |
| **WiX Burn bootstrapper** | `.wixburn`, `WixStdBA`, `BootstrapperCore` | `/quiet /norestart` (`/passive` for progress only) |
| **Advanced Installer** | `Advanced Installer` | `/exenoui /qn /norestart` |
| **Wise Installer** | `WiseMain`, `Wise Installation System` | `/s` |
| **7-Zip SFX** | `;!@Install@!UTF-8!`, `7-Zip SFX`, `7zSFX` | Depends on the embedded config; commonly `-y` or `-gm2` |
| **IExpress / Wextract** | `WEXTRACT`, `IXPROOT` | `/Q /R:N` (`/C:"cmd"` can override the install command) |
| **MSI package** | `.msi` extension or OLE signature | `msiexec /i "<file>.msi" /qn /norestart` |

> Switches are the common defaults for each technology. Vendors can customize or disable them, so always test on a non-production machine, and check `setup.exe /?` where available.

---

## Reading the results

Example output:

```text
Analyzed file:
C:\Temp\vendor-setup.exe

InstallShield  [High confidence]
  - Binary marker found: 'InstallShield'
  - Version info mentions 'InstallShield'
  Silent: /s /v"/qn /norestart"  (setup wrapping an MSI)
  Silent: /s /f1"C:\path\setup.iss"  (InstallScript, response file)

Embedded Windows Installer (MSI) data  [Medium confidence]
  - OLE compound file signature found inside the executable (often a setup.exe wrapping an MSI)
  Silent: Try the wrapper first (see other matches), or extract the MSI and use: msiexec /i "<file>.msi" /qn /norestart

Multiple matches are common (e.g. a bootstrapper that contains an MSI). Prefer the High confidence outer wrapper.
```

**Tips**

- Multiple matches are normal. A bootstrapper often contains an MSI, so use the switches for the **High confidence outer wrapper** first.
- "No known installer signatures detected" means a custom installer, a portable application, or a packed or encrypted file. Try `file.exe /?`, `/help` or `-h`.
- Results are sorted High first, then Medium.

---

## Script structure

| Section | Purpose |
|---------|---------|
| STA check | Relaunches in an STA thread if the host is MTA (required for WPF). |
| `$Definitions` | Table of installer types: name, markers, version keywords, switches. |
| `$OleSignature`, `$MsiSwitch` | MSI signature string and the standard `msiexec` command. |
| `Read-FileChunks` | Reads the head (and tail) of the file, with proper looping and disposal. |
| `Test-Contains` | Ordinal, case-insensitive substring search across several haystacks. |
| `Get-InstallerAnalysis` | Runs all checks and returns findings and notes. |
| `Format-AnalysisResult` | Turns the analysis into display text. |
| XAML and event handlers | The window, the Browse button, and the Analyze button. |

---

## Extending the script

To add a new installer type, add one entry to `$Definitions`:

```powershell
@{ Name = 'Squirrel'
   Markers = @('SquirrelSetup', 'Squirrel.Windows')
   VersionKeywords = @('Squirrel')
   Switches = @('--silent') }
```

| Field | Notes |
|-------|-------|
| `Name` | Display name in the results. |
| `Markers` | Strings to find in the binary. Each is searched as ASCII and UTF-16, case-insensitive. Pick specific strings. Generic words cause false positives. |
| `VersionKeywords` | Strings matched against the version-info fields. |
| `Switches` | One or more suggested switch lines. |

To scan more of each file, change the `-MaxBytes 10MB` argument in the `Read-FileChunks` call inside `Get-InstallerAnalysis`. Larger values use more memory, because each chunk is decoded to strings twice.

---

## Limitations

- **Heuristic only.** Detection relies on strings, so a packed, encrypted, or heavily customized installer may not be recognized, and a file that merely mentions another installer's name can produce a false match (this is why confidence levels are shown).
- **Not exhaustive.** Squirrel, Setup Factory, Clickteam, MSIX/AppX and others are not covered. Add them via `$Definitions`.
- **Switches are defaults.** They reflect the technology, not the specific product.
- **UI thread.** Analysis runs synchronously. The scan is fast (well under a second for typical files) and the cursor changes to a wait cursor, but the window won't repaint mid-scan.
- **Scan window.** Only the first and last 10 MB are scanned. A marker in the middle of a very large installer would be missed.
- **UTF-16 alignment.** UTF-16 strings are decoded from offset 0 of each chunk, so strings stored at odd byte offsets are not found in that pass. PE resources are normally 2-byte aligned, so this rarely matters.

---

## Troubleshooting

| Symptom | Cause / fix |
|---------|-------------|
| Script exits immediately or warns about STA | Run with `powershell.exe -STA -File ...`. This only happens when the script is pasted rather than run from a file. |
| "running scripts is disabled" | Use `-ExecutionPolicy Bypass` as shown in [Usage](#usage), or `Unblock-File .\InstallerDetection-fixed.ps1`. |
| "Error reading file" | The file is locked or access is denied. The script opens files with shared read access, so check NTFS permissions or copy the file locally. |
| Window doesn't appear | Make sure you're on Windows with the .NET Framework / WPF available. WPF is not available on Linux or macOS. |
| Wrong installer reported | Check the evidence lines. A Medium result with only a version-info hit is the weakest signal. Verify with `/?` on the installer. |
| No match for a known installer | The marker string may differ in that version. Open the file in a hex viewer or run `strings`, then add the string to `$Definitions`. |

---

## Changes from the original

| # | Original behavior | Fix |
|---|-------------------|-----|
| 1 | `$buffer[0..7] -eq $msiSignature` used `-eq` on arrays, which filters instead of comparing. | Explicit byte-by-byte comparison. |
| 2 | Scanning for the 3 bytes `MSI` flagged almost every EXE as containing an MSI. | Removed. Replaced by the full 8-byte OLE signature search. |
| 3 | `$versionInfo` could keep a value from a previous click. | Reset to `$null` before each analysis. |
| 4 | File stream was not closed if `Read` threw; `[long]` size used for buffer. | `try/finally` disposal, `[int]` casts, and a read loop. |
| 5 | Only the first 10 MB scanned. | First and last 10 MB scanned. |
| 6 | ASCII-only search missed UTF-16 strings. | ASCII and UTF-16LE searched. |
| 7 | XAML label and result box shared a grid row and overlapped. | Separate rows; result box fills the remaining space; window resizable. |
| 8 | `if ($dialog.ShowDialog())` on a nullable bool. | `-eq $true`. |
| 9 | Empty path caused a parameter-binding error; `-Path` broke on `[ ]` in names. | Empty-path guard and `-LiteralPath` everywhere. |
| 10 | Some patterns and labels were weak or swapped (WiX, 7-Zip SFX, Inno ProductName). | Revised markers, labels, and version-info fields. |
| 11 | No indication of how reliable a match was. | Confidence level and evidence per match. |
| 12 | `$installerDetected` was unused; errors silently swallowed; regex used for literal matching. | Removed dead code, surfaced errors, switched to ordinal `IndexOf`. |
| 13 | Switch text was incomplete (e.g. Inno, InstallShield, NSIS). | Expanded and corrected switch guidance. |
| 14 | STA requirement was implicit. | Automatic STA relaunch. |
