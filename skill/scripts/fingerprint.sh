#!/usr/bin/env bash
# CleanYourAndroid Phase 1: Safety Backup & Hardware/OEM Fingerprinting (macOS / Linux / WSL)
# Usage: ./fingerprint.sh [--serial <id>] [--out-dir <path>] [--json]

set -euo pipefail

SERIAL="${ANDROID_SERIAL:-}"
OUT_DIR=""
JSON_ONLY=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    -s|--serial) SERIAL="$2"; shift 2 ;;
    -o|--out-dir) OUT_DIR="$2"; shift 2 ;;
    --json) JSON_ONLY=1; shift ;;
    -h|--help)
      echo "Usage: $0 [--serial <id>] [--out-dir <path>] [--json]"
      exit 0
      ;;
    *) echo "Unknown argument: $1" >&2; exit 1 ;;
  esac
done

if ! command -v adb >/dev/null 2>&1; then
  echo "Error: adb not found in PATH. Install Android Platform Tools first." >&2
  exit 1
fi

mapfile -t AUTHORIZED < <(adb devices | awk 'NR>1 && $2=="device" {print $1}')
if [[ ${#AUTHORIZED[@]} -eq 0 ]]; then
  echo "Error: No authorized ADB device found. Enable USB Debugging and authorize this PC (adb devices)." >&2
  exit 1
fi

if [[ -z "$SERIAL" ]]; then
  if [[ ${#AUTHORIZED[@]} -gt 1 ]]; then
    echo "Error: Multiple ADB devices connected (${AUTHORIZED[*]}). Pass --serial <id>." >&2
    exit 1
  fi
  SERIAL="${AUTHORIZED[0]}"
fi

ADB() {
  adb -s "$SERIAL" "$@"
}

MANUFACTURER=$(ADB shell getprop ro.product.manufacturer | tr -d '\r')
BRAND=$(ADB shell getprop ro.product.brand | tr -d '\r')
MODEL=$(ADB shell getprop ro.product.model | tr -d '\r')
CODENAME=$(ADB shell getprop ro.product.device | tr -d '\r')
ANDROID_VER=$(ADB shell getprop ro.build.version.release | tr -d '\r')
SDK_VER=$(ADB shell getprop ro.build.version.sdk | tr -d '\r')
SEC_PATCH=$(ADB shell getprop ro.build.version.security_patch | tr -d '\r')
PLATFORM=$(ADB shell getprop ro.board.platform | tr -d '\r')
HARDWARE=$(ADB shell getprop ro.hardware | tr -d '\r')

SAFE_MODEL=$(echo "$MODEL" | tr -c 'A-Za-z0-9._-' '_' | sed 's/_$//')
[[ -z "$SAFE_MODEL" ]] && SAFE_MODEL="AndroidDevice"
TS=$(date +"%Y%m%d_%H%M%S")

if [[ -z "$OUT_DIR" ]]; then
  OUT_DIR="$(pwd)/cleanyourandroid_backup_${SAFE_MODEL}_${TS}"
fi
mkdir -p "$OUT_DIR"

# Mandatory Phase 1 backups
ADB shell pm list packages | tr -d '\r' > "$OUT_DIR/packages_all.txt"
ADB shell pm list packages -e | tr -d '\r' > "$OUT_DIR/packages_enabled.txt"
ADB shell pm list packages -d | tr -d '\r' > "$OUT_DIR/packages_disabled.txt"
ADB shell pm list packages -3 | tr -d '\r' > "$OUT_DIR/packages_3p.txt"
ADB shell settings list global | tr -d '\r' > "$OUT_DIR/settings_global.txt"
ADB shell settings list secure | tr -d '\r' > "$OUT_DIR/settings_secure.txt"
ADB shell cat /proc/meminfo | tr -d '\r' > "$OUT_DIR/meminfo.txt"
ADB shell df -h /data | tr -d '\r' > "$OUT_DIR/df_data.txt"
DF_DATA_KB=$(ADB shell df -k /data | tr -d '\r' | awk 'END{print}')

MEM_TOTAL_KB=$(awk '/^MemTotal:/ {print $2}' "$OUT_DIR/meminfo.txt")
MEM_AVAIL_KB=$(awk '/^MemAvailable:/ {print $2}' "$OUT_DIR/meminfo.txt")
SWAP_TOTAL_KB=$(awk '/^SwapTotal:/ {print $2}' "$OUT_DIR/meminfo.txt")
SWAP_FREE_KB=$(awk '/^SwapFree:/ {print $2}' "$OUT_DIR/meminfo.txt")
MEM_TOTAL_KB=${MEM_TOTAL_KB:-0}
MEM_AVAIL_KB=${MEM_AVAIL_KB:-0}
SWAP_TOTAL_KB=${SWAP_TOTAL_KB:-0}
SWAP_FREE_KB=${SWAP_FREE_KB:-0}
SWAP_USED_KB=$(( SWAP_TOTAL_KB > SWAP_FREE_KB ? SWAP_TOTAL_KB - SWAP_FREE_KB : 0 ))

DATA_FS=$(echo "$DF_DATA_KB" | awk '{print $1}')
DATA_SIZE_KB=$(echo "$DF_DATA_KB" | awk '{print $2}')
DATA_AVAIL_KB=$(echo "$DF_DATA_KB" | awk '{print $4}')
DATA_USE_PCT=$(echo "$DF_DATA_KB" | awk '{print $5}')
DATA_SIZE_KB=${DATA_SIZE_KB:-0}
DATA_AVAIL_KB=${DATA_AVAIL_KB:-0}

STORAGE_TYPE="Unknown"
if [[ "$DATA_FS" == *mmcblk* ]]; then
  STORAGE_TYPE="eMMC"
elif [[ "$DATA_FS" == *sd* || "$DATA_FS" == *dm-* || "$DATA_FS" == *nvme* || "$DATA_FS" == *ufs* ]]; then
  BLK_CHECK=$(ADB shell "ls /sys/block/ 2>/dev/null" | tr -d '\r' || true)
  if [[ "$BLK_CHECK" == *mmcblk* && "$BLK_CHECK" != *sda* ]]; then
    STORAGE_TYPE="eMMC"
  else
    STORAGE_TYPE="UFS"
  fi
fi

# Top RAM consumers
ADB shell dumpsys meminfo 2>/dev/null | tr -d '\r' | awk '
  /Total PSS by process:/ { in_pss=1; next }
  in_pss && /^[[:space:]]*$/ { if (count>0) exit; next }
  in_pss && /^[[:space:]]*[0-9,]+K:/ {
    gsub(/,/, "", $1)
    sub(/K:/, "", $1)
    mb = sprintf("%.1f", $1 / 1024.0)
    print mb " MB\t" $2
    count++
    if (count >= 15) exit
  }
' > "$OUT_DIR/dumpsys_meminfo_top.txt" || true

# Hardware-tier classification
REASONS=()
if (( MEM_TOTAL_KB <= 4194304 )); then
  REASONS+=("MemTotal <= 4 GB")
fi
if (( DATA_AVAIL_KB < 4194304 )); then
  REASONS+=("/data Free < 4 GB")
fi
if [[ "$STORAGE_TYPE" == "eMMC" ]]; then
  REASONS+=("eMMC flash storage detected ($DATA_FS)")
fi

PROFILE="Profile B"
if (( ${#REASONS[@]} > 0 )); then
  PROFILE="Profile A"
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OEM_REF="$(cd "$SCRIPT_DIR/.." && pwd)/references/oem_packages.md"

# Match enabled packages against references/oem_packages.md using python3 if available, else grep
if command -v python3 >/dev/null 2>&1; then
  python3 - "$OUT_DIR" "$SERIAL" "$MANUFACTURER" "$BRAND" "$MODEL" "$CODENAME" "$ANDROID_VER" "$SDK_VER" "$SEC_PATCH" "$PLATFORM" "$HARDWARE" "$MEM_TOTAL_KB" "$MEM_AVAIL_KB" "$SWAP_TOTAL_KB" "$SWAP_USED_KB" "$DATA_FS" "$STORAGE_TYPE" "$DATA_SIZE_KB" "$DATA_AVAIL_KB" "$DATA_USE_PCT" "$PROFILE" "$OEM_REF" "$JSON_ONLY" <<'PYEOF'
import json, os, re, sys
from datetime import datetime

(
    out_dir, serial, manufacturer, brand, model, codename,
    android_ver, sdk_ver, sec_patch, platform, hardware,
    mem_total_kb, mem_avail_kb, swap_total_kb, swap_used_kb,
    data_fs, storage_type, data_size_kb, data_avail_kb, data_use_pct,
    profile, oem_ref, json_only
) = sys.argv[1:24]

mem_total_kb = int(mem_total_kb or 0)
mem_avail_kb = int(mem_avail_kb or 0)
swap_total_kb = int(swap_total_kb or 0)
swap_used_kb = int(swap_used_kb or 0)
data_size_kb = int(data_size_kb or 0)
data_avail_kb = int(data_avail_kb or 0)
json_only = (json_only == "1")

def read_pkgs(fname):
    p = os.path.join(out_dir, fname)
    if not os.path.exists(p): return []
    return [line.split("package:", 1)[1].strip() for line in open(p, encoding="utf-8") if line.startswith("package:")]

pkgs_all = read_pkgs("packages_all.txt")
pkgs_en = set(read_pkgs("packages_enabled.txt"))
pkgs_dis = read_pkgs("packages_disabled.txt")
pkgs_3p = read_pkgs("packages_3p.txt")

top_ram = []
top_path = os.path.join(out_dir, "dumpsys_meminfo_top.txt")
if os.path.exists(top_path):
    for line in open(top_path, encoding="utf-8"):
        parts = line.strip().split("\t")
        if len(parts) == 2:
            top_ram.append({"process": parts[1], "pss_mb": float(parts[0].replace(" MB", ""))})

matched_bloat = {}
all_matched = []
if os.path.exists(oem_ref):
    section = "General"
    for line in open(oem_ref, encoding="utf-8"):
        m = re.match(r"^##\s+(.+)$", line)
        if m:
            section = m.group(1).strip()
            continue
        for pkg in re.findall(r"`([a-zA-Z0-9_]+(?:\.[a-zA-Z0-9_]+)+)`", line):
            if pkg in pkgs_en:
                matched_bloat.setdefault(section, [])
                if pkg not in matched_bloat[section]:
                    matched_bloat[section].append(pkg)
                if pkg not in all_matched:
                    all_matched.append(pkg)

reasons = []
if mem_total_kb <= 4194304: reasons.append(f"MemTotal <= 4 GB ({round(mem_total_kb/1048576, 2)} GB)")
if data_avail_kb < 4194304: reasons.append(f"/data Free < 4 GB ({round(data_avail_kb/1048576, 2)} GB)")
if storage_type == "eMMC": reasons.append(f"eMMC flash storage detected ({data_fs})")

report = {
    "timestamp": datetime.now().astimezone().isoformat(),
    "serial": serial,
    "backup_dir": out_dir,
    "device": {
        "manufacturer": manufacturer, "brand": brand, "model": model, "codename": codename,
        "android": android_ver, "sdk": sdk_ver, "security_patch": sec_patch,
        "soc_platform": platform, "hardware": hardware,
    },
    "resources": {
        "ram_total_gb": round(mem_total_kb / 1048576, 2),
        "ram_available_gb": round(mem_avail_kb / 1048576, 2),
        "swap_total_mb": round(swap_total_kb / 1024, 1),
        "swap_used_mb": round(swap_used_kb / 1024, 1),
        "data_filesystem": data_fs,
        "storage_type": storage_type,
        "data_total_gb": round(data_size_kb / 1048576, 2),
        "data_free_gb": round(data_avail_kb / 1048576, 2),
        "data_used_pct": data_use_pct,
    },
    "classification": {"profile": profile, "reasons": reasons},
    "package_counts": {
        "total": len(pkgs_all), "enabled": len(pkgs_en),
        "disabled": len(pkgs_dis), "third_party": len(pkgs_3p),
    },
    "top_ram_processes": top_ram,
    "matched_bloat_count": len(all_matched),
    "matched_bloat": matched_bloat,
}

json_path = os.path.join(out_dir, "fingerprint.json")
with open(json_path, "w", encoding="utf-8") as f:
    json.dump(report, f, indent=2)

txt_lines = [
    "=== CleanYourAndroid Phase 1 Fingerprint ===",
    f"Timestamp      : {report['timestamp']}",
    f"ADB Serial     : {serial}",
    f"Backup Dir     : {out_dir}",
    f"Device         : {manufacturer} / {brand} {model} ({codename})",
    f"Android / SDK  : Android {android_ver} (SDK {sdk_ver}, Patch {sec_patch})",
    f"SoC / Hardware : {platform} / {hardware}",
    f"RAM            : {report['resources']['ram_available_gb']} GB available / {report['resources']['ram_total_gb']} GB total",
    f"ZRAM Swap      : {report['resources']['swap_used_mb']} MB used / {report['resources']['swap_total_mb']} MB total",
    f"Storage (/data): {report['resources']['data_free_gb']} GB free / {report['resources']['data_total_gb']} GB total ({data_use_pct} used) [{storage_type} | {data_fs}]",
    f"Classification : {profile} ({'; '.join(reasons) if reasons else '>4 GB RAM, >=4 GB free, UFS'})",
    f"Packages       : {len(pkgs_en)} enabled, {len(pkgs_dis)} disabled, {len(pkgs_3p)} 3rd-party",
    f"Matched Bloat  : {len(all_matched)} enabled packages matched in oem_packages.md",
    ""
]
if top_ram:
    txt_lines.append("Top RAM Consumers:")
    for p in top_ram[:10]:
        txt_lines.append(f"  - {p['pss_mb']} MB : {p['process']}")
    txt_lines.append("")
if all_matched:
    txt_lines.append("Matched Bloat Candidates by Category:")
    for sec, plist in matched_bloat.items():
        txt_lines.append(f"  [{sec}]")
        txt_lines.append(f"    {', '.join(plist)}")

txt_path = os.path.join(out_dir, "fingerprint.txt")
with open(txt_path, "w", encoding="utf-8") as f:
    f.write("\n".join(txt_lines) + "\n")

if json_only:
    print(json.dumps(report, indent=2))
else:
    print("\n".join(txt_lines))
    print(f"\nSaved full JSON report to: {json_path}")
PYEOF
else
  # Fallback without python3
  {
    echo "=== CleanYourAndroid Phase 1 Fingerprint ==="
    echo "ADB Serial     : $SERIAL"
    echo "Backup Dir     : $OUT_DIR"
    echo "Device         : $MANUFACTURER / $BRAND $MODEL ($CODENAME)"
    echo "Android / SDK  : Android $ANDROID_VER (SDK $SDK_VER, Patch $SEC_PATCH)"
    echo "SoC / Hardware : $PLATFORM / $HARDWARE"
    echo "RAM (kB)       : $MEM_AVAIL_KB avail / $MEM_TOTAL_KB total"
    echo "Storage (/data): $DATA_AVAIL_KB kB free / $DATA_SIZE_KB kB total ($DATA_USE_PCT) [$STORAGE_TYPE | $DATA_FS]"
    echo "Classification : $PROFILE (${REASONS[*]:-none})"
  } | tee "$OUT_DIR/fingerprint.txt"
fi
