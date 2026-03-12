#!/usr/bin/env bash

set -euo pipefail

export LANG=C
export LC_ALL=C

timestamp="$(date +%Y%m%d_%H%M%S)"
output_file="${HOME}/mac-cli-tools-logs/scutil_details_${timestamp}.txt"
list_only=0
TMP_KEYS=""

usage() {
  cat <<'EOF'
Usage: scutil_details.sh [--output PATH] [--list-only] [--help]

Collects the current macOS dynamic store keys and, by default, their details.

Options:
  --output PATH   Write to a custom output file
  --list-only     Save only the key list, not each key dump
  --help          Show this help text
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
  [[ -n "$TMP_KEYS" && -f "$TMP_KEYS" ]] && rm -f "$TMP_KEYS"
}

parse_args() {
  while (($# > 0)); do
    case "$1" in
      --output)
        [[ $# -ge 2 ]] || {
          echo "--output requires a path" >&2
          exit 1
        }
        output_file="$2"
        shift 2
        ;;
      --output=*)
        output_file="${1#*=}"
        shift
        ;;
      --list-only)
        list_only=1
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

main() {
  parse_args "$@"

  require_command scutil
  require_command awk
  require_command mktemp

  mkdir -p "$(dirname "$output_file")"

  TMP_KEYS="$(mktemp /tmp/scutil_keys.XXXXXX)"
  trap cleanup EXIT INT TERM

  scutil list > "$TMP_KEYS"

  local key_count host_name
  key_count="$(awk 'NF {count++} END {print count+0}' "$TMP_KEYS")"
  host_name="$(scutil --get LocalHostName 2>/dev/null || printf 'N/A')"

  {
    printf 'scutil detail dump\n'
    printf 'Generated: %s\n' "$(date '+%Y-%m-%d %H:%M:%S')"
    printf 'Host: %s\n' "$host_name"
    printf 'Keys found: %s\n' "$key_count"
    if (( key_count == 0 )); then
      printf 'Note: no keys were returned. This can happen in restricted environments.\n'
    fi

    printf '\n=== scutil list ===\n'
    cat "$TMP_KEYS"

    if (( list_only == 0 )); then
      printf '\n=== per-key details ===\n'
      while IFS= read -r key; do
        [[ -n "$key" ]] || continue
        printf '\n--- %s ---\n' "$key"
        if ! scutil show "$key" 2>&1; then
          printf '[failed to read key]\n'
        fi
      done < <(awk 'NF {print $1}' "$TMP_KEYS")
    fi
  } > "$output_file"

  printf 'Saved %s (%s keys)\n' "$output_file" "$key_count"
}

main "$@"
