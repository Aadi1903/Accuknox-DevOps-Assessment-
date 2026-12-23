#!/usr/bin/env bash
# ==============================================================================
# System Health Monitoring Script
# Monitors CPU usage, memory usage, disk utilization, and top running processes.
# Logs all monitoring results and threshold alerts with timestamps.
# ==============================================================================

set -u

# ------------------------------------------------------------------------------
# Configurable Thresholds (percentage) — override via environment variables
# ------------------------------------------------------------------------------
CPU_THRESHOLD="${CPU_THRESHOLD:-80}"
MEM_THRESHOLD="${MEM_THRESHOLD:-80}"
DISK_THRESHOLD="${DISK_THRESHOLD:-80}"

# Log file location (override via LOG_FILE environment variable)
LOG_FILE="${LOG_FILE:-./system_monitor.log}"

# Number of top processes to display
TOP_PROCS="${TOP_PROCS:-5}"

# Track whether any threshold alert was triggered
ALERT_COUNT=0

# ------------------------------------------------------------------------------
# Logging helper: prints to terminal and appends to log file with timestamp
# ------------------------------------------------------------------------------
log_msg() {
    local level="$1"
    local message="$2"
    local timestamp
    timestamp="$(date '+%Y-%m-%d %H:%M:%S')"
    local formatted="[$timestamp] [$level] $message"

    echo "$formatted"
    echo "$formatted" >> "$LOG_FILE" 2>/dev/null || {
        echo "[$timestamp] [WARN] Unable to write to log file: $LOG_FILE" >&2
    }
}

# Check if a required command is available
command_exists() {
    command -v "$1" >/dev/null 2>&1
}

# Compare integer values and emit an alert if threshold is exceeded
check_threshold() {
    local metric="$1"
    local value="$2"
    local threshold="$3"

    if (( value >= threshold )); then
        log_msg "ALERT" "$metric usage is ${value}% (threshold: ${threshold}%) - EXCEEDED!"
        ALERT_COUNT=$((ALERT_COUNT + 1))
    else
        log_msg "OK" "$metric usage is ${value}% (threshold: ${threshold}%)"
    fi
}

# ------------------------------------------------------------------------------
# 1. CPU Usage
# ------------------------------------------------------------------------------
check_cpu() {
    local cpu_usage=""

    if command_exists top; then
        # Extract idle percentage from top batch output and subtract from 100
        cpu_usage=$(top -bn1 2>/dev/null | awk '/Cpu\(s\)/ {
            for (i = 1; i <= NF; i++) {
                if ($i ~ /id,?$/) {
                    idle = $(i-1)
                    gsub(/,/, "", idle)
                    printf "%d", 100 - idle
                    exit
                }
            }
        }')
    elif [[ -r /proc/stat ]]; then
        # Fallback: compute CPU usage from two short /proc/stat samples
        read -r _ u1 n1 s1 i1 w1 q1 sq1 _ < /proc/stat
        sleep 1
        read -r _ u2 n2 s2 i2 w2 q2 sq2 _ < /proc/stat
        local total1=$((u1 + n1 + s1 + i1 + w1 + q1 + sq1))
        local total2=$((u2 + n2 + s2 + i2 + w2 + q2 + sq2))
        local diff_total=$((total2 - total1))
        local diff_idle=$(( (i2 + w2) - (i1 + w1) ))
        if (( diff_total > 0 )); then
            cpu_usage=$(( (100 * (diff_total - diff_idle)) / diff_total ))
        fi
    fi

    if [[ -n "$cpu_usage" && "$cpu_usage" =~ ^[0-9]+$ ]]; then
        check_threshold "CPU" "$cpu_usage" "$CPU_THRESHOLD"
    else
        log_msg "WARN" "Could not determine CPU usage (missing 'top' or readable '/proc/stat')."
    fi
}

# ------------------------------------------------------------------------------
# 2. Memory Usage
# ------------------------------------------------------------------------------
check_memory() {
    local mem_usage=""

    if command_exists free; then
        mem_usage=$(free -m 2>/dev/null | awk '/^Mem:/ { if ($2 > 0) printf "%d", ($3 / $2) * 100 }')
    elif [[ -r /proc/meminfo ]]; then
        # Fallback using /proc/meminfo
        mem_usage=$(awk '
            /^MemTotal:/ { total = $2 }
            /^MemAvailable:/ { avail = $2 }
            END { if (total > 0) printf "%d", ((total - avail) / total) * 100 }
        ' /proc/meminfo)
    fi

    if [[ -n "$mem_usage" && "$mem_usage" =~ ^[0-9]+$ ]]; then
        check_threshold "Memory" "$mem_usage" "$MEM_THRESHOLD"
    else
        log_msg "WARN" "Could not determine memory usage (missing 'free' or readable '/proc/meminfo')."
    fi
}

# ------------------------------------------------------------------------------
# 3. Disk Utilization
# ------------------------------------------------------------------------------
check_disk() {
    if ! command_exists df; then
        log_msg "WARN" "Utility 'df' not found. Skipping disk utilization check."
        return
    fi

    # Check root filesystem ('/') utilization
    local disk_usage
    disk_usage=$(df -P / 2>/dev/null | awk 'NR==2 { gsub(/%/, "", $5); print $5 }')

    if [[ -n "$disk_usage" && "$disk_usage" =~ ^[0-9]+$ ]]; then
        check_threshold "Disk (/)" "$disk_usage" "$DISK_THRESHOLD"
    else
        log_msg "WARN" "Could not parse disk utilization for '/'."
    fi
}

# ------------------------------------------------------------------------------
# 4. Top Running Processes
# ------------------------------------------------------------------------------
check_processes() {
    if ! command_exists ps; then
        log_msg "WARN" "Utility 'ps' not found. Skipping process listing."
        return
    fi

    log_msg "INFO" "Top ${TOP_PROCS} running processes by CPU usage:"
    local procs
    procs=$(ps -eo pid,comm,%cpu,%mem --sort=-%cpu 2>/dev/null | head -n "$((TOP_PROCS + 1))")

    if [[ -n "$procs" ]]; then
        echo "$procs"
        echo "$procs" >> "$LOG_FILE" 2>/dev/null || true
    else
        log_msg "WARN" "Unable to retrieve process list."
    fi
}

# ------------------------------------------------------------------------------
# Main
# ------------------------------------------------------------------------------
main() {
    log_msg "INFO" "========== Starting System Health Check =========="
    check_cpu
    check_memory
    check_disk
    check_processes
    log_msg "INFO" "Summary: ${ALERT_COUNT} alert(s) triggered."
    log_msg "INFO" "========== System Health Check Complete =========="
}

main
