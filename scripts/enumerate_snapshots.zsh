#!/usr/bin/env zsh

set -euo pipefail

export LANG=C
export LC_ALL=C

WITH_SIZES=0

usage() {
  cat <<'EOF'
Usage: enumerate_snapshots.zsh [--with-sizes] [--help]

Lists local APFS and Time Machine snapshots, plus currently visible Time Machine backups.

Options:
  --with-sizes   Estimate snapshot and backup sizes with du (slow, may prompt for sudo)
  --help         Show this help text
EOF
}

require_command() {
  local cmd="$1"
  command -v "$cmd" >/dev/null 2>&1 || {
    echo "Missing required command: $cmd" >&2
    exit 1
  }
}

looks_like_error_output() {
  local text="$1"
  [[ "$text" == *"Unable to run because"* || "$text" == POSIXError\(* || "$text" == *"Operation not permitted"* ]]
}

parse_args() {
  while (( $# > 0 )); do
    case "$1" in
      --with-sizes)
        WITH_SIZES=1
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

show_sizes_for_local_snapshots() {
  local snapshots="$1"
  local computer_name base_path line ts snapshot_path size

  computer_name="$(scutil --get ComputerName 2>/dev/null || echo Unknown)"
  base_path="/Volumes/com.apple.TimeMachine.localsnapshots/Backups.backupdb/$computer_name"

  echo "Approximate local snapshot sizes:"
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    ts="${line##*.TimeMachine.}"
    ts="${ts%.local}"
    snapshot_path="$base_path/$ts"
    if [[ -d "$snapshot_path" ]]; then
      size="$(sudo du -sh "$snapshot_path" 2>/dev/null | awk '{print $1}')"
      printf '  %-8s %s\n' "${size:-unknown}" "$ts"
    else
      printf '  %-8s %s\n' "n/a" "$ts"
    fi
  done <<< "$snapshots"
}

show_sizes_for_backups() {
  local backups="$1"
  local backup size

  echo "Approximate backup sizes:"
  while IFS= read -r backup; do
    [[ -n "$backup" ]] || continue
    size="$(sudo du -sh "$backup" 2>/dev/null | awk '{print $1}')"
    printf '  %-8s %s\n' "${size:-unknown}" "$backup"
  done <<< "$backups"
}

main() {
  parse_args "$@"

  require_command tmutil
  require_command diskutil
  require_command scutil
  require_command sw_vers
  require_command awk

  if (( WITH_SIZES )) && [[ ${EUID:-$(id -u)} -ne 0 ]]; then
    sudo -v
  fi

  local host_name local_snapshots local_count apfs_layout apfs_containers apfs_snapshots backups backup_count oldest newest destination_info backups_unavailable=0

  host_name="$(scutil --get LocalHostName 2>/dev/null || echo N/A)"
  local_snapshots="$(tmutil listlocalsnapshots / 2>/dev/null | grep 'com.apple.TimeMachine' || true)"
  local_count="$(printf '%s\n' "$local_snapshots" | awk 'NF {count++} END {print count+0}')"
  apfs_layout="$(diskutil list 2>&1 || true)"
  apfs_containers="$(diskutil apfs list 2>&1 || true)"
  apfs_snapshots="$(diskutil apfs listSnapshots / 2>&1 || true)"
  backups="$(tmutil listbackups 2>/dev/null || true)"
  if looks_like_error_output "$backups"; then
    backups_unavailable=1
    backups=""
  fi
  backup_count="$(printf '%s\n' "$backups" | awk 'NF {count++} END {print count+0}')"
  oldest="$(printf '%s\n' "$backups" | awk 'NF {print; exit}')"
  newest="$(printf '%s\n' "$backups" | awk 'NF {line=$0} END {print line}')"
  destination_info="$(tmutil destinationinfo 2>/dev/null || true)"

  echo "macOS Snapshot Report"
  echo "Generated: $(date '+%Y-%m-%d %H:%M:%S')"
  echo "Host: $host_name"
  echo "macOS: $(sw_vers -productVersion)"

  echo ""
  echo "== APFS Layout =="
  if looks_like_error_output "$apfs_layout"; then
    echo "APFS layout data is unavailable in this environment."
    printf '%s\n' "$apfs_layout" | sed 's/^/  /'
  elif [[ -n "$apfs_layout" ]]; then
    printf '%s\n' "$apfs_layout"
  else
    echo "APFS layout data is unavailable in this environment."
  fi

  echo ""
  echo "== APFS Containers =="
  if looks_like_error_output "$apfs_containers"; then
    echo "APFS container data is unavailable in this environment."
    printf '%s\n' "$apfs_containers" | sed 's/^/  /'
  elif [[ -n "$apfs_containers" ]]; then
    printf '%s\n' "$apfs_containers"
  else
    echo "APFS container data is unavailable in this environment."
  fi

  echo ""
  echo "== Local Time Machine Snapshots =="
  if (( local_count == 0 )); then
    echo "No local snapshots found."
  else
    printf '%s\n' "$local_snapshots"
    echo "Count: $local_count"
    if (( WITH_SIZES )); then
      show_sizes_for_local_snapshots "$local_snapshots"
    fi
  fi

  echo ""
  echo "== APFS System Snapshots =="
  if looks_like_error_output "$apfs_snapshots"; then
    echo "APFS system snapshot data is unavailable in this environment."
    printf '%s\n' "$apfs_snapshots" | sed 's/^/  /'
  elif [[ -n "$apfs_snapshots" ]]; then
    printf '%s\n' "$apfs_snapshots" | sed 's/^/  /'
  else
    echo "No APFS system snapshots reported."
  fi

  echo ""
  echo "== Time Machine Destinations =="
  if [[ -n "$destination_info" ]]; then
    printf '%s\n' "$destination_info"
  else
    echo "No destination info available."
  fi

  echo ""
  echo "== Time Machine Backups =="
  if (( backups_unavailable )); then
    echo "Mounted backup details are unavailable in this environment."
  elif (( backup_count == 0 )); then
    echo "No mounted Time Machine backups found."
  else
    printf '%s\n' "$backups"
    echo "Count: $backup_count"
    echo "Oldest: ${oldest:-n/a}"
    echo "Newest: ${newest:-n/a}"
    if (( WITH_SIZES )); then
      show_sizes_for_backups "$backups"
    fi
  fi

  echo ""
  echo "== Summary =="
  echo "Local snapshots: $local_count"
  echo "External backups: $backup_count"
  if (( WITH_SIZES )); then
    echo "Size estimation was enabled. These numbers are approximate and can be slow to collect."
  fi
}

main "$@"
