#!/usr/bin/env zsh

set -euo pipefail

ROOT_DIR="${0:A:h}"
SCRIPTS_DIR="${ROOT_DIR}/scripts"

typeset -ga TOOL_KEYS
typeset -gA TOOL_LABEL TOOL_DESC TOOL_INTERP TOOL_PATH TOOL_SAFE_ARGS TOOL_NEEDS_SUDO

usage() {
  cat <<'EOF'
Usage: mac-cli-tools.zsh [--list] [--run KEY [args...]] [--help]

Without arguments, opens an interactive menu.

Options:
  --list            List available tools
  --run KEY [...]   Run a tool by key, passing any remaining args through
  --help            Show this help text
EOF
}

register_tool() {
  local key="$1"
  local label="$2"
  local desc="$3"
  local interp="$4"
  local path="$5"
  local safe_args="$6"
  local needs_sudo="$7"

  TOOL_KEYS+=("$key")
  TOOL_LABEL[$key]="$label"
  TOOL_DESC[$key]="$desc"
  TOOL_INTERP[$key]="$interp"
  TOOL_PATH[$key]="$path"
  TOOL_SAFE_ARGS[$key]="$safe_args"
  TOOL_NEEDS_SUDO[$key]="$needs_sudo"
}

init_tools() {
  register_tool "dashboard" "MacBook Usage Dashboard" "MacBook comfort and upgrade guidance" "zsh" "scripts/macbook_usage_dashboard.zsh" "" "no"
  register_tool "updates" "macOS System Update" "Check or install macOS system updates" "zsh" "scripts/macos_system_update.sh" "--check-only" "no"
  register_tool "cpu" "CPU Check" "CPU limits, blockers, and power snapshot" "zsh" "scripts/cpu_check.zsh" "" "no"
  register_tool "thermal" "Thermal Check" "Short thermal log and summary" "zsh" "scripts/temp_check.zsh" "--duration 60 --interval 15" "no"
  register_tool "scutil" "scutil Details" "Dump dynamic store keys and details" "bash" "scripts/scutil_details.sh" "--list-only" "no"
  register_tool "snapshots" "Snapshot Enumeration" "List APFS and Time Machine snapshots" "zsh" "scripts/enumerate_snapshots.zsh" "" "no"
  register_tool "network-cleanup" "Idle Network Cleanup" "Dry-run cleanup of idle virtual interfaces" "zsh" "scripts/cleanup_idle_utun.zsh" "--dry-run" "auto"
  register_tool "stats" "System Stats" "Compact macOS hardware summary" "zsh" "scripts/system_stats.zsh" "" "no"
}

should_use_sudo() {
  local key="$1"
  shift || true
  local policy="${TOOL_NEEDS_SUDO[$key]}"

  case "$policy" in
    yes) return 0 ;;
    no) return 1 ;;
    auto)
      local arg
      for arg in "$@"; do
        case "$arg" in
          --dry-run|--help|-h|--version)
            return 1
            ;;
        esac
      done
      [[ "$key" == "network-cleanup" ]] && return 0
      return 1
      ;;
    *)
      return 1
      ;;
  esac
}

list_tools() {
  local key
  echo "Available tools:"
  for key in "${TOOL_KEYS[@]}"; do
    echo "- ${key}: ${TOOL_LABEL[$key]} - ${TOOL_DESC[$key]}"
  done
}

run_tool() {
  local key="$1"
  shift || true

  [[ -n "${TOOL_LABEL[$key]:-}" ]] || {
    echo "Unknown tool key: $key" >&2
    list_tools >&2
    exit 1
  }

  local script_path="${ROOT_DIR}/${TOOL_PATH[$key]}"
  [[ -f "$script_path" ]] || {
    echo "Missing script: $script_path" >&2
    exit 1
  }

  local -a cmd
  if should_use_sudo "$key" "$@"; then
    cmd=(sudo "${TOOL_INTERP[$key]}" "$script_path")
  else
    cmd=("${TOOL_INTERP[$key]}" "$script_path")
  fi

  if (( $# > 0 )); then
    cmd+=("$@")
  elif [[ -n "${TOOL_SAFE_ARGS[$key]}" ]]; then
    local -a default_args=( ${(z)TOOL_SAFE_ARGS[$key]} )
    cmd+=("${default_args[@]}")
  fi

  echo ""
  echo "Running: ${TOOL_LABEL[$key]}"
  echo "Command: ${cmd[*]}"
  echo ""
  "${cmd[@]}"
}

menu_loop() {
  local choice key extra_args

  while true; do
    echo ""
    echo "mac-cli-tools"
    echo "-------------"

    local i=1
    for key in "${TOOL_KEYS[@]}"; do
      printf '%2d) %-18s %s\n' "$i" "$key" "${TOOL_DESC[$key]}"
      (( i += 1 ))
    done
    echo " q) quit"

    read "choice?Choose a tool: "
    case "$choice" in
      q|Q|quit|exit)
        return 0
        ;;
      <->)
        (( choice >= 1 && choice <= ${#TOOL_KEYS[@]} )) || {
          echo "Invalid selection."
          continue
        }
        key="${TOOL_KEYS[$choice]}"
        ;;
      *)
        key="$choice"
        [[ -n "${TOOL_LABEL[$key]:-}" ]] || {
          echo "Invalid selection."
          continue
        }
        ;;
    esac

    echo ""
    echo "${TOOL_LABEL[$key]}"
    echo "${TOOL_DESC[$key]}"
    if [[ -n "${TOOL_SAFE_ARGS[$key]}" ]]; then
      echo "Default menu args: ${TOOL_SAFE_ARGS[$key]}"
    else
      echo "Default menu args: none"
    fi
    read "extra_args?Extra args (press Enter for default menu args): "
    if [[ -n "$extra_args" ]]; then
      local -a extra_words=( ${(z)extra_args} )
      run_tool "$key" "${extra_words[@]}"
    else
      run_tool "$key"
    fi

    echo ""
    read "choice?Press Enter to return to the menu..."
  done
}

main() {
  init_tools

  case "${1:-}" in
    --help|-h)
      usage
      ;;
    --list)
      list_tools
      ;;
    --run)
      [[ $# -ge 2 ]] || {
        echo "--run requires a tool key" >&2
        exit 1
      }
      shift
      local key="$1"
      shift || true
      run_tool "$key" "$@"
      ;;
    "")
      menu_loop
      ;;
    *)
      echo "Unknown option: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
}

main "$@"
