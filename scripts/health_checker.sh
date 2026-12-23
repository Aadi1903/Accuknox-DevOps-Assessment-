#!/usr/bin/env bash
# ==============================================================================
# Application Health Checker Script
# Checks the availability of a given HTTP/HTTPS URL using curl, logs the result
# with a timestamp, and returns an exit code (0 = UP, non-zero = DOWN/error).
# ==============================================================================

set -u

# Configuration
LOG_FILE="${LOG_FILE:-./health_checker.log}"
TIMEOUT_SECONDS="${TIMEOUT_SECONDS:-10}"

# ------------------------------------------------------------------------------
# Logging helper: prints to terminal and appends to log file with timestamp
# ------------------------------------------------------------------------------
log_msg() {
    local status="$1"
    local message="$2"
    local timestamp
    timestamp="$(date '+%Y-%m-%d %H:%M:%S')"
    local formatted="[$timestamp] [$status] $message"

    echo "$formatted"
    echo "$formatted" >> "$LOG_FILE" 2>/dev/null || {
        echo "[$timestamp] [WARN] Unable to write to log file: $LOG_FILE" >&2
    }
}

usage() {
    echo "Usage: $0 <application_url>"
    echo "Example: $0 http://localhost:4499"
    echo "Optional env vars: TIMEOUT_SECONDS (default: 10), LOG_FILE (default: ./health_checker.log)"
}

# ------------------------------------------------------------------------------
# Validate command-line arguments
# ------------------------------------------------------------------------------
if [[ $# -ne 1 || -z "${1:-}" ]]; then
    usage
    exit 2
fi

URL="$1"

# Basic URL format check (must start with http:// or https://)
if [[ ! "$URL" =~ ^https?:// ]]; then
    log_msg "ERROR" "Invalid URL format: '$URL'. URL must start with http:// or https://."
    exit 2
fi

# ------------------------------------------------------------------------------
# Ensure curl is installed
# ------------------------------------------------------------------------------
if ! command -v curl >/dev/null 2>&1; then
    log_msg "ERROR" "Required utility 'curl' is not installed or not in PATH."
    exit 3
fi

# ------------------------------------------------------------------------------
# Check application availability using curl
# ------------------------------------------------------------------------------
HTTP_CODE="$(curl -s -o /dev/null -w '%{http_code}' --max-time "$TIMEOUT_SECONDS" --connect-timeout "$TIMEOUT_SECONDS" "$URL" 2>/dev/null)"
CURL_EXIT=$?

if [[ $CURL_EXIT -ne 0 ]]; then
    log_msg "DOWN" "URL=${URL} | Failed to connect or timed out (curl exit code: ${CURL_EXIT}, HTTP code: ${HTTP_CODE:-000})"
    exit 1
fi

# Evaluate HTTP response code
if [[ "$HTTP_CODE" =~ ^[23][0-9]{2}$ ]]; then
    log_msg "UP" "URL=${URL} | HTTP Status: ${HTTP_CODE}"
    exit 0
elif [[ "$HTTP_CODE" =~ ^[45][0-9]{2}$ ]]; then
    log_msg "DOWN" "URL=${URL} | HTTP Status: ${HTTP_CODE}"
    exit 1
else
    log_msg "DOWN" "URL=${URL} | Unexpected HTTP Status: ${HTTP_CODE}"
    exit 1
fi
