#!/usr/bin/env zsh

set -euo pipefail

export LANG=C
export LC_ALL=C

LOGFILE="${HOME}/mac-cli-tools-logs/thermal_log_$(date +%Y%m%d_%H%M%S).txt"
INTERVAL=30
DURATION=300
TMPFILE=""

usage() {
  cat <<'EOF'
Usage: temp_check.zsh [options]

Logs CPU temperature, fan speed, and thermal state over time.

Options:
  --interval N     Seconds between samples (default: 30)
  --duration N     Total run time in seconds (default: 300)
  --output PATH    Write the log to a custom file
  --help           Show this help text
EOF
}

require_command() {
  local cmd="$1"
  command -v "$cmd" >/dev/null 2>&1 || {
    echo "Missing required command: $cmd" >&2
    exit 1
  }
}

cleanup() {
  [[ -n "$TMPFILE" && -f "$TMPFILE" ]] && rm -f "$TMPFILE"
}

parse_args() {
  while (( $# > 0 )); do
    case "$1" in
      --interval)
        [[ $# -ge 2 ]] || {
          echo "--interval requires a number" >&2
          exit 1
        }
        INTERVAL="$2"
        shift 2
        ;;
      --interval=*)
        INTERVAL="${1#*=}"
        shift
        ;;
      --duration)
        [[ $# -ge 2 ]] || {
          echo "--duration requires a number" >&2
          exit 1
        }
        DURATION="$2"
        shift 2
        ;;
      --duration=*)
        DURATION="${1#*=}"
        shift
        ;;
      --output)
        [[ $# -ge 2 ]] || {
          echo "--output requires a path" >&2
          exit 1
        }
        LOGFILE="$2"
        shift 2
        ;;
      --output=*)
        LOGFILE="${1#*=}"
        shift
        ;;
      --help|-h)
        usage
        exit 0
        ;;
      *)
        echo "Unknown option: $1" >&2
        usage >&2
        exit 1
        ;;
    esac
  done

  [[ "$INTERVAL" == <-> && "$INTERVAL" -gt 0 ]] || {
    echo "--interval must be a positive integer" >&2
    exit 1
  }

  [[ "$DURATION" == <-> && "$DURATION" -gt 0 ]] || {
    echo "--duration must be a positive integer" >&2
    exit 1
  }
}

log_line() {
  print -r -- "$1" | tee -a "$LOGFILE"
}

main() {
  parse_args "$@"

  require_command istats
  require_command pmset
  require_command mktemp
  require_command awk
  require_command grep
  require_command tee

  mkdir -p "$(dirname "$LOGFILE")"
  TMPFILE="$(mktemp /tmp/thermal_raw.XXXXXX)"
  trap cleanup EXIT INT TERM

  log_line "==== Thermal Logging Started: $(date '+%Y-%m-%d %H:%M:%S') ===="
  log_line "Interval: ${INTERVAL}s | Duration: ${DURATION}s | Log: ${LOGFILE}"
  log_line ""

  local end sample_count
  end=$(( SECONDS + DURATION ))
  sample_count=0

  while (( SECONDS < end )); do
    {
      echo "=== [$(date '+%Y-%m-%d %H:%M:%S')] ==="
      istats cpu temp
      istats fan speed
      pmset -g therm
      echo ""
    } | tee -a "$LOGFILE" | tee -a "$TMPFILE"
    (( sample_count += 1 ))
    sleep "$INTERVAL"
  done

  log_line "==== Logging Ended: $(date '+%Y-%m-%d %H:%M:%S') ===="
  log_line ""

  local avg_temp max_fan throttle_flags
  avg_temp="$(awk '
    /CPU temp/ {
      line=$0
      sub(/^.*CPU temp:[[:space:]]*/, "", line)
      gsub(/[^0-9.]/, "", line)
      if (line != "") {
        sum += line
        count += 1
      }
    }
    END {
      if (count > 0) printf "%.1f", sum / count
    }
  ' "$TMPFILE")"
  max_fan="$(awk '
    /Fan([[:space:]][0-9]+)?[[:space:]]speed/ {
      line=$0
      sub(/^.*speed:[[:space:]]*/, "", line)
      sub(/[[:space:]]*RPM.*$/, "", line)
      gsub(/[^0-9.]/, "", line)
      if (line != "") {
        value = line + 0
        if (value > max) max = value
        found = 1
      }
    }
    END {
      if (found) printf "%.0f", max
    }
  ' "$TMPFILE")"
  throttle_flags="$(grep -Ei 'CPU_Speed_Limit|Thermal warning' "$TMPFILE" | grep -v '= 100' || true)"

  [[ -n "$avg_temp" ]] || {
    echo "No CPU temperature samples were captured. Check that iStats is installed and can read sensors." >&2
    exit 1
  }
  [[ -n "$max_fan" ]] || max_fan="N/A"

  log_line "==== Thermal Summary (Generated: $(date '+%Y-%m-%d %H:%M:%S')) ===="
  log_line "Samples collected         : ${sample_count}"
  log_line "Average CPU Temperature   : ${avg_temp} C"
  log_line "Maximum Fan Speed         : ${max_fan} RPM"
  log_line ""
  log_line "==== Interpretation ===="

  if awk -v value="$avg_temp" 'BEGIN {exit (value >= 80) ? 0 : 1}'; then
    log_line "Warning: average CPU temperature is high. The cooling system is working hard and throttling risk is real."
  elif awk -v value="$avg_temp" 'BEGIN {exit (value >= 70) ? 0 : 1}'; then
    log_line "Note: CPU temperature is elevated. This can be normal under load, but sustained heat is worth watching."
  else
    log_line "CPU temperature stayed in a comfortable range."
  fi

  if [[ "$max_fan" != "N/A" ]]; then
    if (( max_fan >= 6000 )); then
      log_line "Warning: fan speed reached saturation levels."
    elif (( max_fan >= 4500 )); then
      log_line "Note: fans ramped up noticeably, but stayed below full saturation."
    else
      log_line "Fan speed stayed relatively modest."
    fi
  else
    log_line "Fan speed data was not available."
  fi

  if [[ -n "$throttle_flags" ]]; then
    log_line "Warning: thermal throttling or CPU speed limiting was detected."
    printf '%s\n' "$throttle_flags" | tee -a "$LOGFILE"
  else
    log_line "No thermal throttling or CPU speed limiting was detected."
  fi
}

main "$@"
