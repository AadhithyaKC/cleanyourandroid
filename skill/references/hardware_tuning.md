# Hardware Tuning Reference (eMMC vs. UFS, ZRAM, & <=3 GB RAM Replacements)

Use this guide alongside Phase 2 of `SKILL.md` to understand *why* Profile A and Profile B diverge and what lightweight app replacements to recommend on severely constrained devices (`<= 3 GB` RAM).

---

## 1. Storage Behavior: eMMC (`mmcblk`) vs. UFS (`sda` / `dm-`)

| Metric / Behavior | eMMC 5.1 (`mmcblk*`) | UFS 2.1 / 2.2 / 3.x / 4.0 (`sda*` / `dm-*`) |
|---|---|---|
| **I/O Queue** | Half-duplex, single command queue | Full-duplex, multi-queue (read + write concurrently) |
| **Random 4K Read/Write** | ~10–30 MB/s write; stalls under concurrent writes | ~100–400+ MB/s; handles concurrent background I/O |
| **AOT Compilation (`speed-profile`)** | **Avoid.** Expands `/data/app` oat/vdex caches, wears flash, and triggers I/O stalls during compilation. | **Selective only (5–15 daily apps).** Faster app cold-start without noticeable I/O bottleneck. |
| **TRIM (`sm fstrim`)** | **Critical.** Run `adb shell sm fstrim` after uninstalling/clearing packages so the eMMC controller reclaims erased blocks. | Beneficial after large cleanups, though modern UFS handles background GC better. |
| **Cache Hygiene** | Always run `pm clear <pkg>` before `pm uninstall -k --user 0 <pkg>` and `pm trim-caches 999999999999` to free `/data` blocks. | Same cleanup is safe and keeps `/data` lean. |

---

## 2. ZRAM Swap Trade-Offs on Low-Core / Low-RAM SoCs (e.g., MediaTek Helio P35 / G35 `mt6765`)

Many budget devices (`<= 4 GB` RAM, e.g., `mt6765` Cortex-A53 octa-core or quad-core SoCs) ship with aggressive ZRAM (often 1.5–3 GB compressed swap in RAM) and OEM "RAM Expansion" (disk-backed swapfile on eMMC).

- **Why ZRAM hurts on weak CPU cores:** Compressing/decompressing pages in ZRAM consumes CPU cycles. When `SwapUsed` stays near `SwapTotal` and `MemAvailable` is `< 400 MB`, the device enters **kswapd thrashing** — UI frames drop, touch input lags, and apps reload constantly.
- **Why OEM "RAM Expansion" (swap on eMMC) hurts:** Writing swap pages to slow eMMC flash causes severe UI freezes and accelerates flash wear. Recommend **disabling OEM RAM Expansion** in Settings if the device uses eMMC.
- **Rootless Mitigations (Profile A):**
  1. **Cap cached processes:** `settings put global activity_manager_constants "max_cached_processes=8"` prevents Android from keeping 20–32 stale app processes alive in ZRAM.
  2. **Enable App Freezer:** `settings put global cached_apps_freezer enabled` (Android 11+) freezes cached apps instead of letting them wake up and thrash swap.
  3. **Restrict heavy background apps:** Place non-messaging, non-UPI apps into `restricted` standby buckets (`am set-standby-bucket <pkg> restricted` + `cmd appops set <pkg> RUN_ANY_IN_BACKGROUND ignore`).
  4. **Disable window blurs & animations:** `disable_window_blurs 1` and `0` animation scales reduce SurfaceFlinger GPU/CPU overhead on weak Mali/PowerVR GPUs.

---

## 3. Lightweight Replacements for `<= 3 GB` RAM Devices

Heavy OEM launchers, full Chromium browsers, and bloated keyboards can consume 300–600 MB of RAM combined. On `<= 3 GB` devices, suggest these lightweight alternatives **before** disabling the stock equivalent:

| Category | Heavy Stock / Common App | Lightweight Replacement | Notes |
|---|---|---|---|
| **Launcher** | One UI Home, ColorOS Launcher, MIUI Launcher, Pixel Launcher | **Niagara Launcher**, **Olauncher**, or **Lawnchair** (lightweight config) | **Never** uninstall/disable the stock launcher until a replacement is installed and set as default Home app. |
| **Keyboard** | Gboard (with stickers/GIFs/cloud sync) or OEM keyboards | **Heliboard** (offline, open-source) or **Simple Keyboard** | Cuts keyboard RAM footprint from ~120–180 MB down to ~20–35 MB. |
| **Browser** | Full Chrome / Samsung Internet / HeyTap Browser (~300+ MB) | **Via Browser** (~10 MB, uses Android System WebView) or **Privacy Browser** | Ideal for quick lookups on `<= 3 GB` RAM; keep Chrome only if needed for PWAs/passwords. |
| **Gallery / Files** | Google Photos / OEM Cloud Galleries | **Fossify Gallery** / **Files by Google** (or **Simple File Manager**) | Avoids background photo indexing and cloud sync wakeups. |
