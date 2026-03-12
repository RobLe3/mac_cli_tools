#!/usr/bin/env zsh

set -euo pipefail

export LANG=C
export LC_ALL=C

usage() {
  cat <<'EOF'
Usage: system_stats.zsh [--help]

Shows a compact macOS hardware and version summary.
EOF
}

get_value() {
  local pattern="$1"
  local source_text="$2"
  printf '%s\n' "$source_text" | awk -F': ' -v pat="$pattern" '$0 ~ pat {print $2; exit}'
}

main() {
  case "${1:-}" in
    --help|-h)
      usage
      exit 0
      ;;
    "")
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 1
      ;;
  esac

  local hardware_data model_name model_id cpu_label memory_label os_version build_version
  hardware_data="$(system_profiler SPHardwareDataType 2>/dev/null)"

  model_name="$(get_value 'Model Name' "$hardware_data")"
  model_id="$(get_value 'Model Identifier' "$hardware_data")"
  cpu_label="$(get_value 'Chip' "$hardware_data")"
  [[ -n "$cpu_label" ]] || cpu_label="$(get_value 'Processor Name' "$hardware_data")"
  [[ -n "$cpu_label" ]] || cpu_label="$(sysctl -n machdep.cpu.brand_string 2>/dev/null || echo Unknown)"
  memory_label="$(get_value 'Memory' "$hardware_data")"
  os_version="$(sw_vers -productVersion 2>/dev/null)"
  build_version="$(sw_vers -buildVersion 2>/dev/null)"

  echo "System Stats"
  echo "Timestamp: $(date '+%Y-%m-%d %H:%M:%S')"
  echo "Model: ${model_name:-Unknown} (${model_id:-Unknown})"
  echo "CPU / Chip: ${cpu_label:-Unknown}"
  echo "Memory: ${memory_label:-Unknown}"
  echo "macOS: ${os_version:-Unknown} (${build_version:-Unknown})"
}

main "$@"
