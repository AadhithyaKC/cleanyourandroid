---
name: cleanyourandroid
description: Universal, rootless ADB Android optimization, debloating, and system-wide ad-blocking skill. Automatically fingerprints device manufacturer, brand, SoC, RAM, storage, and Android version via ADB, creates a full pre-action backup and per-device rollback script, removes OEM telemetry/ads/lock-screen magazines safely, configures AdGuard Private DNS, and applies hardware-tier-specific performance tuning.
---

# CleanYourAndroid — Universal Rootless ADB Optimizer

Execute this workflow strictly in order whenever a user asks to optimize, debloat, speed up, or block ads on an Android device.

## Phase 1: Safety Backup & Hardware/OEM Fingerprinting (Mandatory First Step)
1. **Fast Path (Recommended):** Run the cross-platform Phase 1 helper script from the skill directory:
   - Windows (PowerShell): `powershell -ExecutionPolicy Bypass -File scripts/fingerprint.ps1`
   - macOS / Linux / WSL: `bash scripts/fingerprint.sh`
   This verifies `adb devices`, creates `./cleanyourandroid_backup_<MODEL>_<YYYYMMDD_HHMMSS>/`, dumps all package lists, settings, `/proc/meminfo`, `df -h /data`, top RAM consumers, and matched OEM bloat into `fingerprint.json` and `fingerprint.txt`.
2. **Manual Equivalent (if scripts cannot be run):**
   1. Verify ADB connectivity (`adb devices`). Never proceed without an authorized `device`.
   2. Create a timestamped local backup folder (`./cleanyourandroid_backup_<MODEL>_<YYYYMMDD_HHMMSS>/`) and save:
      - Full package lists (`pm list packages`, `-e`, `-d`, `-3`)
      - `settings list global` and `settings list secure`
      - `/proc/meminfo` and `df -h /data`
   3. Read device hardware and OEM identity:
      - Manufacturer / Brand / Model: `ro.product.manufacturer`, `ro.product.brand`, `ro.product.model`
      - OS / SDK / Security Patch: `ro.build.version.release`, `ro.build.version.sdk`, `ro.build.version.security_patch`
      - Chipset & Storage Type: `ro.board.platform`, `ro.hardware`, and `df -h /data` (`mmcblk` = eMMC flash; `sda`/`dm-` = UFS)
      - Total RAM (`MemTotal` from `/proc/meminfo`) and Free `/data` Storage (`Avail`)

## Phase 2: Hardware-Tier Classification
Load `references/hardware_tuning.md` for eMMC vs. UFS storage behavior, ZRAM swap trade-offs, and `<= 3 GB` lightweight app replacements. Classify the device into one of two profiles before changing any system settings:

### Profile A: Low-RAM or Tight-Storage (`MemTotal <= 4 GB` OR `/data` Free `< 4 GB` OR eMMC storage)
- **Storage Reclamation:** Run `adb shell pm trim-caches 999999999999` and run `pm clear <pkg>` before `pm uninstall -k --user 0 <pkg>` to reclaim app data.
- **No AOT Compilation:** Skip `cmd package compile -m speed-profile` because AOT compilation expands `/data/app` oat/vdex caches and worsens storage pressure.
- **UI & Memory Thrashing Relief:**
  - `settings put global disable_window_blurs 1`
  - `settings put global window_animation_scale 0`
  - `settings put global transition_animation_scale 0`
  - `settings put global animator_duration_scale 0`
  - `settings put global cached_apps_freezer enabled`
  - `settings put global activity_manager_constants "max_cached_processes=8"`
  - `adb shell sm fstrim`
- **Background Hogs:** Identify top RAM consumers (`dumpsys meminfo`), disable heavy unused Google search feeds (`com.google.android.googlequicksearchbox`) if approved by the user, and place non-messaging/non-UPI background apps into `restricted` standby buckets (`am set-standby-bucket <pkg> restricted` + `cmd appops set <pkg> RUN_ANY_IN_BACKGROUND ignore`).

### Profile B: Mid/High-RAM (`MemTotal > 4 GB` AND `/data` Free `>= 4 GB`)
- **UI Snappiness:** Set `window_animation_scale`, `transition_animation_scale`, and `animator_duration_scale` to `0.5`.
- **Selective AOT Compilation:** Ask the user which 5–15 daily apps they use most (never compile all packages—that wastes storage and battery), then compile only those selected packages:
  `adb shell cmd package compile -m speed-profile -f <package_name>`

## Phase 3: Cross-OEM Telemetry, Tracker & Ad Removal
Load `references/oem_packages.md` and filter against the device's enabled packages (`pm list packages -e`) matching its manufacturer/brand:
- **Never touch core dialer, SMS, camera, gallery, settings, permission controller, Play Services (`gms`), or OEM launcher** (unless the user explicitly installs a replacement launcher first).
- Use `pm uninstall -k --user 0 <pkg>`; if an OEM protects a package with `DELETE_FAILED_INTERNAL_ERROR`, fall back to `pm disable-user --user 0 <pkg>`.
- Log every removed or disabled package into the backup directory.

## Phase 4: System-Wide Ad Blocking
1. Set Android Private DNS to AdGuard DNS:
   - `adb shell settings put global private_dns_mode hostname`
   - `adb shell settings put global private_dns_specifier dns.adguard-dns.com`
2. Disable ad tracking & background radio scans:
   - `adb shell settings put secure limit_ad_tracking 1`
   - `adb shell settings put global wifi_scan_always_enabled 0`
   - `adb shell settings put global ble_scan_always_enabled 0`
3. Instruct the user to verify Chrome's **Use secure DNS** is set to **Use current service provider** (so Chrome does not bypass Private DNS) and apply a static lock screen wallpaper to purge cached Lock Screen Magazine/Glance frames.

## Phase 5: Rollback Script Generation & Post-Reboot Verification
1. Generate a device-specific `rollback_<MODEL>.ps1` (and `rollback_<MODEL>.sh`) inside the backup folder that reinstalls all removed packages (`cmd package install-existing`), re-enables disabled packages (`pm enable`), resets restricted standby buckets to `active`, and restores default `settings` values.
2. Prompt `adb reboot`, then compare post-reboot `MemAvailable`, ZRAM swap usage (`SwapTotal - SwapFree`), and `/data` free space against the Phase 1 baseline.
