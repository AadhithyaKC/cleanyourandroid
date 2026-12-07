# cleanyourandroid

A universal, rootless ADB Android optimization project packaged as a portable `skill.zip` that any AI agent can load to inspect, debloat, ad-block, and tune any Android phone—with mandatory pre-flight backups and auto-generated per-device rollback scripts.

---

## Quick Start (Use with Any AI Assistant)

1. **Prerequisites on your computer & phone:**
   - Install **Android Platform Tools (`adb`)** and ensure `adb` is in your `PATH`.
   - Enable **Developer Options** -> **USB Debugging** on your Android device, connect via USB, and tap **Allow** on the RSA fingerprint prompt (`adb devices` should show `device`).
2. **Load `skill.zip` into your AI assistant:**
   - Download [`skill.zip`](skill.zip) from this repository (or clone the repo and use `skill/` directly).
   - Attach `skill.zip` (or point your agent to `skill/SKILL.md`) in **Antigravity, Claude, ChatGPT, Gemini, or Cursor** and say:
     > **"Optimize my connected Android phone using cleanyourandroid."**
3. **What the agent will do (5-Phase Workflow):**
   - **Phase 1 — Backup & Fingerprinting:** Runs `skill/scripts/fingerprint.ps1` (Windows) or `skill/scripts/fingerprint.sh` (macOS/Linux/WSL) to snapshot all installed packages, `global`/`secure` settings, `/proc/meminfo`, `df -h /data`, top RAM consumers, and matched OEM bloat into `./cleanyourandroid_backup_<MODEL>_<YYYYMMDD_HHMMSS>/`.
   - **Phase 2 — Hardware-Tier Branching:**
     - **Profile A (`<= 4 GB` RAM, `< 4 GB` free `/data`, or eMMC flash):** Trims caches, clears app data before uninstalling, skips AOT compilation to protect flash space/I/O, disables window blurs & animations (`0x`), enables `cached_apps_freezer`, caps `max_cached_processes=8`, runs `sm fstrim`, and restricts heavy background hogs.
     - **Profile B (`> 4 GB` RAM and `>= 4 GB` free `/data` on UFS):** Sets `0.5x` animations and runs selective `speed-profile` AOT compilation only on 5–15 user-selected daily apps.
   - **Phase 3 — Cross-OEM Debloating:** Removes telemetry, trackers, ad stubs, and Lock Screen Magazines (`pm uninstall -k --user 0`, falling back to `pm disable-user --user 0` on OEM-protected packages).
   - **Phase 4 — System-Wide Ad Blocking:** Configures Android Private DNS to AdGuard DNS (`dns.adguard-dns.com`), limits ad tracking, disables background Wi-Fi/BLE scanning, and guides Chrome Secure DNS verification.
   - **Phase 5 — Rollback & Verification:** Generates per-device `rollback_<MODEL>.ps1` and `rollback_<MODEL>.sh` scripts inside the backup folder, reboots, and compares post-reboot `MemAvailable`, ZRAM swap, and `/data` free space against the baseline.

---

## Supported OEMs & Package Coverage

Curated package lists live in [`skill/references/oem_packages.md`](skill/references/oem_packages.md):
- **Universal / Cross-Brand:** Meta stubs (`com.facebook.*`), Glance Lock Screen ads, Google Ad Services.
- **Oppo / Realme / OnePlus** (ColorOS / Realme UI / OxygenOS / HeyTap)
- **Xiaomi / Redmi / POCO** (MIUI / HyperOS — MSA, analytics, fashiongallery, etc.)
- **Samsung** (One UI — DiagMonAgent, Rubin, Samsung Free, Bixby, Game Tools, etc.)
- **Vivo / iQOO** (Funtouch OS / OriginOS)
- **Motorola** (MyUX / Hello UI)

---

## Safety Guarantees

- **100% Rootless:** Uses standard `adb shell` commands (`pm uninstall -k --user 0`, `pm disable-user`, `settings put`, `am set-standby-bucket`). No bootloader unlock, no root, no system partition modifications.
- **Core System Protection:** Never touches dialer, SMS, camera, gallery, settings, permission controller, Google Play Services (`com.google.android.gms`), or the stock launcher (unless you install and set a replacement launcher first).
- **Mandatory Local Backup:** Nothing is modified until packages and settings are backed up locally. Backup directories (`*backup_*/`) are gitignored via `.gitignore`.

---

## Rollback Steps

Every run generates `rollback_<MODEL>.ps1` (Windows) and `rollback_<MODEL>.sh` (macOS/Linux) inside your timestamped backup folder (`cleanyourandroid_backup_<MODEL>_<YYYYMMDD_HHMMSS>/`).

To undo all changes on your device:
- **Windows (PowerShell):**
  ```powershell
  powershell -ExecutionPolicy Bypass -File .\cleanyourandroid_backup_<MODEL>_<TIMESTAMP>\rollback_<MODEL>.ps1
  ```
- **macOS / Linux / WSL:**
  ```bash
  bash ./cleanyourandroid_backup_<MODEL>_<TIMESTAMP>/rollback_<MODEL>.sh
  ```

The rollback script reinstalls removed system packages (`cmd package install-existing`), re-enables disabled packages (`pm enable`), resets standby buckets to `active`, and restores your original `settings` values.

---

## Repository Structure

```text
cleanyourandroid/
├── skill/
│   ├── SKILL.md                      # 5-phase universal agent workflow
│   ├── references/
│   │   ├── oem_packages.md           # Cross-OEM telemetry/ad/bloat package lists
│   │   └── hardware_tuning.md        # eMMC vs UFS, ZRAM, & <=3GB replacements
│   └── scripts/
│       ├── fingerprint.ps1           # Phase 1 Windows PowerShell helper
│       └── fingerprint.sh            # Phase 1 macOS/Linux/WSL helper
├── skill.zip                         # Portable skill bundle for any AI assistant
├── README.md
└── .gitignore
```
