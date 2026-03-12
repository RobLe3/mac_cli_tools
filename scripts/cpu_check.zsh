#!/usr/bin/env zsh

set -o pipefail

export LANG=C
export LC_ALL=C

TOP_COUNT=5

usage() {
  cat <<'EOF'
Usage: cpu_check.zsh [--top N] [--help]

Quick macOS CPU and power snapshot:
  --top N   Show the top N CPU consumers (default: 5)
  --help    Show this help text
EOF
}

require_command() {
  local cmd="$1"
  command -v "$cmd" >/dev/null 2>&1 || {
    echo "Missing required command: $cmd" >&2
    exit 1
  }
}

print_section() {
  echo ""
  echo "== $1 =="
}

show_or_note() {
  local content="$1"
  local note="$2"
  if [[ -n "$content" ]]; then
    printf '%s\n' "$content"
  else
    echo "$note"
  fi
}

parse_args() {
  while (( $# > 0 )); do
    case "$1" in
      --top)
        [[ $# -ge 2 ]] || {
          echo "--top requires a number" >&2
          exit 1
        }
        [[ "$2" == <-> ]] || {
          echo "--top requires an integer" >&2
          exit 1
        }
        (( "$2" > 0 )) || {
          echo "--top must be greater than zero" >&2
          exit 1
        }
        TOP_COUNT="$2"
        shift 2
        ;;
      --top=*)
        TOP_COUNT="${1#*=}"
        [[ "$TOP_COUNT" == <-> ]] || {
          echo "--top requires an integer" >&2
          exit 1
        }
        (( TOP_COUNT > 0 )) || {
          echo "--top must be greater than zero" >&2
          exit 1
        }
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
}

show_top_cpu() {
  local ps_output output
  if ! ps_output="$(ps -A -o pid=,%cpu=,command= 2>/dev/null)"; then
    echo "Top CPU list is unavailable in this environment."
    return
  fi

  output="$(printf '%s\n' "$ps_output" | sort -nr -k2 | head -n "$TOP_COUNT")"
  if [[ -n "$output" ]]; then
    printf '%s\n' "$output"
  else
    echo "No process data available."
  fi
}

main() {
  parse_args "$@"

  require_command pmset
  require_command ps
  require_command sort
  require_command head
  require_command uptime

  local therm_output assertions_output power_output load_output limits_summary blockers_summary blocker_owners

  therm_output="$(pmset -g therm 2>/dev/null || true)"
  assertions_output="$(pmset -g assertions 2>/dev/null || true)"
  power_output="$(pmset -g batt 2>/dev/null || true)"
  load_output="$(uptime 2>/dev/null || true)"

  limits_summary="$(printf '%s\n' "$therm_output" | grep -E 'CPU_Speed_Limit|CPU_Scheduler_Limit' || true)"
  blockers_summary="$(printf '%s\n' "$assertions_output" | awk '
    /^(UserIsActive|PreventUserIdleDisplaySleep|PreventSystemSleep|ExternalMedia|PreventUserIdleSystemSleep|NetworkClientActive)[[:space:]]+[[:digit:]]/ {
      if ($NF != 0) print
    }'
  )"
  blocker_owners="$(printf '%s\n' "$assertions_output" | awk '
    /named:/ && /(PreventUserIdleSystemSleep|PreventSystemSleep|PreventUserIdleDisplaySleep|UserIsActive|ExternalMedia)/ { print }'
  )"

  echo "macOS CPU Check"
  echo "Timestamp: $(date '+%Y-%m-%d %H:%M:%S')"

  print_section "Thermal Limits"
  show_or_note "$limits_summary" "No thermal CPU limits reported."

  print_section "Current Load"
  show_or_note "$load_output" "Load average unavailable."

  print_section "Sleep Blockers"
  show_or_note "$blockers_summary" "No active sleep-prevention assertions found."

  print_section "Owning Processes"
  show_or_note "$blocker_owners" "No blocking processes found."

  print_section "Top CPU Processes"
  show_top_cpu

  print_section "Power Source"
  show_or_note "$(printf '%s\n' "$power_output" | grep -E 'Now drawing from|InternalBattery' || true)" "Power source unavailable."
}

main "$@"
