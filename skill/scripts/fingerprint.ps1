<#
.SYNOPSIS
    CleanYourAndroid Phase 1: Safety Backup & Hardware/OEM Fingerprinting (Windows PowerShell)
.DESCRIPTION
    Verifies ADB connectivity, creates a timestamped backup directory, dumps packages/settings/meminfo/storage,
    identifies SoC/RAM/storage type (eMMC vs UFS), extracts top RAM consumers, matches installed packages against
    references/oem_packages.md, classifies into Profile A or Profile B, and outputs a clean JSON + text report.
.PARAMETER Serial
    Optional ADB device serial (defaults to the single connected device or $env:ANDROID_SERIAL).
.PARAMETER OutDir
    Optional output backup directory. Defaults to ./cleanyourandroid_backup_<MODEL>_<YYYYMMDD_HHMMSS>.
.PARAMETER Json
    Output raw JSON only to stdout (in addition to saving fingerprint.json in the backup folder).
#>
[CmdletBinding()]
param(
    [string]$Serial = $env:ANDROID_SERIAL,
    [string]$OutDir = "",
    [switch]$Json
)

$ErrorActionPreference = "Stop"

function Invoke-Adb {
    param([string[]]$AdbArgs)
    if ($Serial) {
        $allArgs = @("-s", $Serial) + $AdbArgs
    } else {
        $allArgs = $AdbArgs
    }
    $output = & adb @allArgs 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "ADB command failed (adb $($allArgs -join ' ')): $output"
    }
    return ($output -join "`n").TrimEnd()
}

# 1. Verify ADB availability and authorized device
if (-not (Get-Command adb -ErrorAction SilentlyContinue)) {
    Write-Error "adb not found in PATH. Install Android Platform Tools first."
    exit 1
}

$devicesRaw = (& adb devices) -split "`r?`n" | Where-Object { $_ -match "\S" -and $_ -notmatch "^List of devices" }
$authorized = @()
foreach ($line in $devicesRaw) {
    if ($line -match "^(\S+)\s+device(\s|$)") {
        $authorized += $Matches[1]
    }
}

if ($authorized.Count -eq 0) {
    Write-Error "No authorized ADB device found. Enable USB Debugging and authorize this PC (`adb devices`)."
    exit 1
}

if (-not $Serial) {
    if ($authorized.Count -gt 1) {
        Write-Error "Multiple ADB devices connected ($($authorized -join ', ')). Pass -Serial <id>."
        exit 1
    }
    $Serial = $authorized[0]
} elseif ($authorized -notcontains $Serial) {
    Write-Error "Device '$Serial' is not in 'device' state. Connected authorized devices: $($authorized -join ', ')"
    exit 1
}

# 2. Gather device properties
$manufacturer = (Invoke-Adb @("shell", "getprop", "ro.product.manufacturer")).Trim()
$brand        = (Invoke-Adb @("shell", "getprop", "ro.product.brand")).Trim()
$model        = (Invoke-Adb @("shell", "getprop", "ro.product.model")).Trim()
$deviceCode   = (Invoke-Adb @("shell", "getprop", "ro.product.device")).Trim()
$androidVer   = (Invoke-Adb @("shell", "getprop", "ro.build.version.release")).Trim()
$sdkVer       = (Invoke-Adb @("shell", "getprop", "ro.build.version.sdk")).Trim()
$secPatch     = (Invoke-Adb @("shell", "getprop", "ro.build.version.security_patch")).Trim()
$platform     = (Invoke-Adb @("shell", "getprop", "ro.board.platform")).Trim()
$hardware     = (Invoke-Adb @("shell", "getprop", "ro.hardware")).Trim()

$safeModel = ($model -replace '[^A-Za-z0-9._-]', '_')
if (-not $safeModel) { $safeModel = "AndroidDevice" }
$timestamp = Get-Date -Format "yyyyMMdd_HHmmss"

if (-not $OutDir) {
    $OutDir = Join-Path (Get-Location) "cleanyourandroid_backup_${safeModel}_${timestamp}"
}
New-Item -ItemType Directory -Force -Path $OutDir | Out-Null

# 3. Mandatory Phase 1 Backups
$pkgAll      = Invoke-Adb @("shell", "pm", "list", "packages")
$pkgEnabled  = Invoke-Adb @("shell", "pm", "list", "packages", "-e")
$pkgDisabled = Invoke-Adb @("shell", "pm", "list", "packages", "-d")
$pkg3p       = Invoke-Adb @("shell", "pm", "list", "packages", "-3")
$setGlobal   = Invoke-Adb @("shell", "settings", "list", "global")
$setSecure   = Invoke-Adb @("shell", "settings", "list", "secure")
$meminfoRaw  = Invoke-Adb @("shell", "cat", "/proc/meminfo")
$dfDataRaw   = Invoke-Adb @("shell", "df", "-h", "/data")
$dfDataKbRaw = Invoke-Adb @("shell", "df", "-k", "/data")

$pkgAll      | Set-Content -Encoding UTF8 (Join-Path $OutDir "packages_all.txt")
$pkgEnabled  | Set-Content -Encoding UTF8 (Join-Path $OutDir "packages_enabled.txt")
$pkgDisabled | Set-Content -Encoding UTF8 (Join-Path $OutDir "packages_disabled.txt")
$pkg3p       | Set-Content -Encoding UTF8 (Join-Path $OutDir "packages_3p.txt")
$setGlobal   | Set-Content -Encoding UTF8 (Join-Path $OutDir "settings_global.txt")
$setSecure   | Set-Content -Encoding UTF8 (Join-Path $OutDir "settings_secure.txt")
$meminfoRaw  | Set-Content -Encoding UTF8 (Join-Path $OutDir "meminfo.txt")
$dfDataRaw   | Set-Content -Encoding UTF8 (Join-Path $OutDir "df_data.txt")

# 4. Parse RAM & Swap
function Get-MemKb {
    param([string]$Text, [string]$Key)
    if ($Text -match "(?m)^${Key}:\s+(\d+)\s+kB") {
        return [int64]$Matches[1]
    }
    return 0
}

$memTotalKb = Get-MemKb $meminfoRaw "MemTotal"
$memAvailKb = Get-MemKb $meminfoRaw "MemAvailable"
$swapTotalKb = Get-MemKb $meminfoRaw "SwapTotal"
$swapFreeKb  = Get-MemKb $meminfoRaw "SwapFree"
$swapUsedKb  = [math]::Max(0, $swapTotalKb - $swapFreeKb)

$memTotalGb = [math]::Round($memTotalKb / 1048576.0, 2)
$memAvailGb = [math]::Round($memAvailKb / 1048576.0, 2)

# 5. Parse /data Storage & Storage Type (eMMC vs UFS)
$dataLine = ($dfDataKbRaw -split "`r?`n" | Where-Object { $_ -match "\S" } | Select-Object -Last 1).Trim()
$dataParts = $dataLine -split "\s+"
$dataFs = if ($dataParts.Count -ge 1) { $dataParts[0] } else { "unknown" }
$dataSizeKb  = if ($dataParts.Count -ge 2 -and $dataParts[1] -match "^\d+$") { [int64]$dataParts[1] } else { 0 }
$dataAvailKb = if ($dataParts.Count -ge 4 -and $dataParts[3] -match "^\d+$") { [int64]$dataParts[3] } else { 0 }
$dataUsePct  = if ($dataParts.Count -ge 5) { $dataParts[4] } else { "unknown" }

$dataSizeGb  = [math]::Round($dataSizeKb / 1048576.0, 2)
$dataAvailGb = [math]::Round($dataAvailKb / 1048576.0, 2)

$storageType = "Unknown"
if ($dataFs -match "mmcblk") {
    $storageType = "eMMC"
} elseif ($dataFs -match "sd[a-z]|dm-|nvme|ufs") {
    # Check block device queue/rotational or ufs host if dm- is used
    $ufsCheck = ""
    try { $ufsCheck = Invoke-Adb @("shell", "ls /sys/class/scsi_host/ 2>/dev/null; ls /sys/block/ 2>/dev/null") } catch {}
    if ($ufsCheck -match "mmcblk" -and $ufsCheck -notmatch "sda") {
        $storageType = "eMMC"
    } else {
        $storageType = "UFS"
    }
}

# 6. Top RAM consumers from dumpsys meminfo
$topRam = @()
try {
    $dumpsysMem = Invoke-Adb @("shell", "dumpsys", "meminfo")
    $lines = $dumpsysMem -split "`r?`n"
    $inPssSection = $false
    foreach ($l in $lines) {
        if ($l -match "Total PSS by process:") {
            $inPssSection = $true
            continue
        }
        if ($inPssSection) {
            if ($l -match "^\s*$") {
                if ($topRam.Count -gt 0) { break }
                continue
            }
            if ($l -match "^\s*([\d,]+)K:\s+(\S+)\s*(?:\(pid\s+(\d+).*\))?") {
                $pssKb = [int64]($Matches[1] -replace ",", "")
                $proc  = $Matches[2]
                $topRam += [pscustomobject]@{
                    process = $proc
                    pss_mb  = [math]::Round($pssKb / 1024.0, 1)
                }
                if ($topRam.Count -ge 15) { break }
            }
        }
    }
    ($topRam | ForEach-Object { "$($_.pss_mb) MB`t$($_.process)" }) | Set-Content -Encoding UTF8 (Join-Path $OutDir "dumpsys_meminfo_top.txt")
} catch {
    # Non-fatal if dumpsys meminfo times out on heavily loaded devices
}

# 7. Match enabled packages against references/oem_packages.md
$enabledSet = [System.Collections.Generic.HashSet[string]]::new()
foreach ($line in ($pkgEnabled -split "`r?`n")) {
    if ($line -match "^package:(\S+)") {
        [void]$enabledSet.Add($Matches[1].Trim())
    }
}

$oemRefPath = Join-Path (Split-Path -Parent $PSScriptRoot) "references\oem_packages.md"
$matchedBloat = [ordered]@{}
$allMatchedPkgs = [System.Collections.Generic.List[string]]::new()

if (Test-Path $oemRefPath) {
    $currentSection = "General"
    foreach ($line in (Get-Content $oemRefPath)) {
        if ($line -match "^##\s+(.+)$") {
            $currentSection = $Matches[1].Trim()
            continue
        }
        $pkgMatches = [regex]::Matches($line, '`([a-zA-Z0-9_]+(?:\.[a-zA-Z0-9_]+)+)`')
        foreach ($m in $pkgMatches) {
            $pkg = $m.Groups[1].Value
            if ($enabledSet.Contains($pkg)) {
                if (-not $matchedBloat.Contains($currentSection)) {
                    $matchedBloat[$currentSection] = [System.Collections.Generic.List[string]]::new()
                }
                if (-not $matchedBloat[$currentSection].Contains($pkg)) {
                    $matchedBloat[$currentSection].Add($pkg)
                }
                if (-not $allMatchedPkgs.Contains($pkg)) {
                    $allMatchedPkgs.Add($pkg)
                }
            }
        }
    }
}

# 8. Classify Hardware Tier (Profile A vs Profile B)
$reasons = @()
if ($memTotalKb -le 4194304) { $reasons += "MemTotal <= 4 GB ($memTotalGb GB)" }
if ($dataAvailKb -lt 4194304) { $reasons += "/data Free < 4 GB ($dataAvailGb GB)" }
if ($storageType -eq "eMMC") { $reasons += "eMMC flash storage detected ($dataFs)" }

$profile = if ($reasons.Count -gt 0) { "Profile A" } else { "Profile B" }

# 9. Build Report Object
$report = [ordered]@{
    timestamp        = (Get-Date -Format "o")
    serial           = $Serial
    backup_dir       = $OutDir
    device           = [ordered]@{
        manufacturer   = $manufacturer
        brand          = $brand
        model          = $model
        codename       = $deviceCode
        android        = $androidVer
        sdk            = $sdkVer
        security_patch = $secPatch
        soc_platform   = $platform
        hardware       = $hardware
    }
    resources        = [ordered]@{
        ram_total_gb      = $memTotalGb
        ram_available_gb  = $memAvailGb
        swap_total_mb     = [math]::Round($swapTotalKb / 1024.0, 1)
        swap_used_mb      = [math]::Round($swapUsedKb / 1024.0, 1)
        data_filesystem   = $dataFs
        storage_type      = $storageType
        data_total_gb     = $dataSizeGb
        data_free_gb      = $dataAvailGb
        data_used_pct     = $dataUsePct
    }
    classification   = [ordered]@{
        profile = $profile
        reasons = $reasons
    }
    package_counts   = [ordered]@{
        total       = ($pkgAll -split "`r?`n" | Where-Object { $_ -match "^package:" }).Count
        enabled     = $enabledSet.Count
        disabled    = ($pkgDisabled -split "`r?`n" | Where-Object { $_ -match "^package:" }).Count
        third_party = ($pkg3p -split "`r?`n" | Where-Object { $_ -match "^package:" }).Count
    }
    top_ram_processes = $topRam
    matched_bloat_count = $allMatchedPkgs.Count
    matched_bloat       = $matchedBloat
}

$jsonText = $report | ConvertTo-Json -Depth 6
$jsonPath = Join-Path $OutDir "fingerprint.json"
$jsonText | Set-Content -Encoding UTF8 $jsonPath

# Human-readable text summary
$txtLines = @(
    "=== CleanYourAndroid Phase 1 Fingerprint ===",
    "Timestamp      : $($report.timestamp)",
    "ADB Serial     : $Serial",
    "Backup Dir     : $OutDir",
    "Device         : $manufacturer / $brand $model ($deviceCode)",
    "Android / SDK  : Android $androidVer (SDK $sdkVer, Patch $secPatch)",
    "SoC / Hardware : $platform / $hardware",
    "RAM            : $memAvailGb GB available / $memTotalGb GB total",
    "ZRAM Swap      : $($report.resources.swap_used_mb) MB used / $($report.resources.swap_total_mb) MB total",
    "Storage (/data): $dataAvailGb GB free / $dataSizeGb GB total ($dataUsePct used) [$storageType | $dataFs]",
    "Classification : $profile $(if ($reasons.Count -gt 0) { '(' + ($reasons -join '; ') + ')' } else { '(>4 GB RAM, >=4 GB free, UFS)' })",
    "Packages       : $($report.package_counts.enabled) enabled, $($report.package_counts.disabled) disabled, $($report.package_counts.third_party) 3rd-party",
    "Matched Bloat  : $($allMatchedPkgs.Count) enabled packages matched in oem_packages.md",
    ""
)
if ($topRam.Count -gt 0) {
    $txtLines += "Top RAM Consumers:"
    foreach ($p in ($topRam | Select-Object -First 10)) {
        $txtLines += "  - $($p.pss_mb) MB : $($p.process)"
    }
    $txtLines += ""
}
if ($allMatchedPkgs.Count -gt 0) {
    $txtLines += "Matched Bloat Candidates by Category:"
    foreach ($sec in $matchedBloat.Keys) {
        $txtLines += "  [$sec]"
        $txtLines += "    $($matchedBloat[$sec] -join ', ')"
    }
}

$txtPath = Join-Path $OutDir "fingerprint.txt"
$txtLines -join "`n" | Set-Content -Encoding UTF8 $txtPath

if ($Json) {
    Write-Output $jsonText
} else {
    Write-Output ($txtLines -join "`n")
    Write-Output ""
    Write-Output "Saved full JSON report to: $jsonPath"
}
