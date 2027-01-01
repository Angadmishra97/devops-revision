#!/bin/bash

BASE_DIR="$(cd "$(dirname "$0")/.." && pwd)"

CONFIG="$BASE_DIR/config/monitor.conf"
LOG_DIR="$BASE_DIR/logs"

mkdir -p "$LOG_DIR"

if [ ! -f "$CONFIG" ]; then
    echo "ERROR: Configuration file missing"
    exit 2
fi

source "$CONFIG"

HEALTH_LOG="$LOG_DIR/health.log"
ALERT_LOG="$LOG_DIR/alerts.log"

status=0

generate_report() {

    echo "=============================="
    echo "Date: $(date)"
    echo "Hostname: $(hostname)"

    cpu_load=$(awk '{print $1}' /proc/loadavg)
    cores=$(nproc)

    echo "CPU Load: $cpu_load"
    echo "CPU Cores: $cores"

    ram=$(free | awk '/^Mem:/ {
        printf "%.0f", ($2-$7)/$2*100
    }')

    echo "RAM Usage: ${ram}%"

    if [ "$ram" -ge "$RAM_THRESHOLD" ]; then
        echo "WARNING: High RAM usage"
        status=1
    fi

    disk=$(df -P / | awk 'NR==2 {
        gsub("%","",$5)
        print $5
    }')

    echo "Disk Usage: ${disk}%"

    if [ "$disk" -ge "$DISK_THRESHOLD" ]; then
        echo "WARNING: High disk usage"
        status=1
    fi

    if curl -fsS --max-time 5 "$CHECK_URL" \
        -o /dev/null 2>/dev/null
    then
        echo "HTTP Status: OK"
    else
        echo "HTTP Status: FAILED"
        status=1
    fi

    if [ "$status" -eq 0 ]; then
        echo "Overall Status: HEALTHY"
    else
        echo "Overall Status: WARNING"
    fi

    echo "=============================="
}

report=$(mktemp) || exit 2
trap 'rm -f "$report"' EXIT

generate_report > "$report"

tee -a "$HEALTH_LOG" < "$report"

if [ "$status" -ne 0 ]; then
    cat "$report" >> "$ALERT_LOG"
fi

exit "$status"
