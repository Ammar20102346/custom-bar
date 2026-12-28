#!/usr/bin/env bash
# Fast hardware snapshot for the custom-bar system monitor popout.
# Prints plain key=value lines consumed by services/SystemStats.qml.
# Only called while the system popout is open.
export LC_ALL=C
set +e

# ---- CPU ------------------------------------------------------------------
model=$(awk -F': ' '/^model name/{print $2; exit}' /proc/cpuinfo 2>/dev/null)
printf 'cpu_model=%s\n' "$model"
cores=$(nproc 2>/dev/null || grep -c '^processor' /proc/cpuinfo)
printf 'cpu_cores=%s\n' "$cores"
awk '/^cpu /{printf "cpu_stat="; for (i = 2; i <= NF; i++) printf "%s%s", $i, (i == NF ? "\n" : " "); exit}' /proc/stat 2>/dev/null
load1=$(awk '{print $1}' /proc/loadavg 2>/dev/null)
printf 'load1=%s\n' "$load1"

# ---- temperatures (hwmon) -------------------------------------------------
cpu_temp=""
nvme_temp=""
for h in /sys/class/hwmon/hwmon*; do
    [ -r "$h/name" ] || continue
    name=$(cat "$h/name" 2>/dev/null)
    case "$name" in
        coretemp|k10temp|zenpower)
            if [ -z "$cpu_temp" ] && [ -r "$h/temp1_input" ]; then
                cpu_temp=$(awk '{printf "%.1f", $1 / 1000}' "$h/temp1_input" 2>/dev/null)
            fi
            ;;
        nvme)
            if [ -z "$nvme_temp" ] && [ -r "$h/temp1_input" ]; then
                nvme_temp=$(awk '{printf "%.1f", $1 / 1000}' "$h/temp1_input" 2>/dev/null)
            fi
            ;;
    esac
done
printf 'cpu_temp=%s\n' "$cpu_temp"
printf 'nvme_temp=%s\n' "$nvme_temp"

# ---- memory ---------------------------------------------------------------
awk '
/^MemTotal:/     { print "mem_total_kb=" $2 }
/^MemAvailable:/ { print "mem_avail_kb=" $2 }
/^SwapTotal:/    { print "swap_total_kb=" $2 }
/^SwapFree:/     { print "swap_free_kb=" $2 }
' /proc/meminfo 2>/dev/null

# ---- GPU (NVIDIA first, generic sysfs fallback) ---------------------------
gpu_name=""
gpu_util=""
gpu_mem_used=""
gpu_mem_total=""
gpu_temp=""
gpu_power=""
if command -v nvidia-smi >/dev/null 2>&1; then
    line=$(nvidia-smi --query-gpu=name,utilization.gpu,memory.used,memory.total,temperature.gpu,power.draw --format=csv,noheader,nounits 2>/dev/null | head -n 1)
    if [ -n "$line" ]; then
        IFS=',' read -r gpu_name gpu_util gpu_mem_used gpu_mem_total gpu_temp gpu_power <<< "$line"
        gpu_name=${gpu_name#"${gpu_name%%[![:space:]]*}"}
        gpu_name=${gpu_name%"${gpu_name##*[![:space:]]}"}
        gpu_util=${gpu_util//[[:space:]]/}
        gpu_mem_used=${gpu_mem_used//[[:space:]]/}
        gpu_mem_total=${gpu_mem_total//[[:space:]]/}
        gpu_temp=${gpu_temp//[[:space:]]/}
        gpu_power=${gpu_power//[[:space:]]/}
    fi
fi
if [ -z "$gpu_name" ]; then
    for busy in /sys/class/drm/card[0-9]*/device/gpu_busy_percent; do
        [ -r "$busy" ] || continue
        gpu_util=$(cat "$busy" 2>/dev/null)
        dev=${busy%/gpu_busy_percent}
        for h in "$dev"/hwmon/hwmon*; do
            if [ -r "$h/temp1_input" ]; then
                gpu_temp=$(awk '{printf "%.1f", $1 / 1000}' "$h/temp1_input" 2>/dev/null)
                break
            fi
        done
        gpu_name=$(lspci -mm 2>/dev/null | awk -F'"' '/VGA|3D|Display/{print $4 " " $6; exit}')
        break
    done
fi
printf 'gpu_name=%s\n' "$gpu_name"
printf 'gpu_util=%s\n' "$gpu_util"
printf 'gpu_mem_used=%s\n' "$gpu_mem_used"
printf 'gpu_mem_total=%s\n' "$gpu_mem_total"
printf 'gpu_temp=%s\n' "$gpu_temp"
printf 'gpu_power=%s\n' "$gpu_power"

# ---- real block-device filesystems (>= 1 GiB) -----------------------------
df -PT -B1 -x tmpfs -x devtmpfs -x efivarfs -x squashfs -x fuse -x fuse.portal -x overlay -x iso9660 2>/dev/null \
    | awk 'NR > 1 && $1 ~ /^\/dev\// && ($3 + 0) >= 1073741824 {
        printf "disk=%s|%s|%s|%s|%s|%s\n", $7, $2, $3, $4, $5, $1
    }'
