#!/usr/bin/env zsh
#
# File: macos_system_update.sh
# Name: macOS System Update Script
# Version: 1.28
# Date: 2026-03-12
#
# Purpose:
# - show recent macOS system update history
# - check Apple update connectivity
# - list available updates
# - optionally install them
# - optionally schedule a graceful reboot if one is required

set -euo pipefail
{ set +x +v 2>/dev/null || true; }

export LANG=C
export LC_ALL=C

VERSION="1.28"
NOW="$(/bin/date '+%Y-%m-%d %H:%M:%S')"
LOG="/tmp/macos_update_$(/bin/date +%Y%m%d_%H%M%S).log"
CHECK_ONLY=0
ASSUME_YES=0
REBOOT_MINUTES=2
KEEPALIVE_PID=""

usage() {
  cat <<'EOF'
Usage: macos_system_update.sh [options]

Options:
  --check-only          Show history and available updates without installing
  --yes                 Skip confirmation prompts
  --reboot-minutes N    Schedule reboot after N minutes if needed (default: 2)
  --help                Show this help text
EOF
}

section() {
  printf "\n==> %s\n" "$1"
}

require_command() {
  local cmd="$1"
  command -v "$cmd" >/dev/null 2>&1 || {
    printf "Missing required command: %s\n" "$cmd" >&2
    exit 1
  }
}

prompt_yes_no() {
  local prompt="$1"
  local default_answer="${2:-N}"
  local answer

  printf "%s" "$prompt"
  read -rk 1 answer || answer="$default_answer"
  printf "\n"
  [[ "$answer" == [Yy] ]]
}

cleanup() {
  if [[ -n "$KEEPALIVE_PID" ]]; then
    kill "$KEEPALIVE_PID" >/dev/null 2>&1 || true
  fi
}

start_sudo_keepalive() {
  sudo -v || {
    printf "Sudo failed.\n"
    exit 1
  }

  (
    while true; do
      sleep 30
      sudo -n true >/dev/null 2>&1 || exit 0
    done
  ) >/dev/null 2>&1 &
  KEEPALIVE_PID="$!"
}

spinner() {
  local pid="$1"
  shift
  local msg="${*:-Processing updates...}"
  local frames=('|' '/' '-' '\')
  local i=0 cols

  cols="$(tput cols 2>/dev/null || echo 80)"
  while kill -0 "$pid" >/dev/null 2>&1; do
    printf "\r[%s] %s" "${frames[i]}" "$msg"
    (( i = (i + 1) % 4 ))
    sleep 0.1
  done
  printf "\r%*s\r" "$cols" ""
}

schedule_graceful_reboot() {
  local minutes="${1:-2}"
  local note="Updates installed, rebooting in ${minutes} minute(s). Save work."

  printf "Scheduling reboot in %s minute(s)...\n" "$minutes"
  osascript -e "display dialog \"$note\" buttons {\"OK\"} with icon caution giving up after 10" >/dev/null 2>&1 || true
  sudo /sbin/shutdown -r +"$minutes" "$note"
  printf "Reboot scheduled. Cancel with: sudo killall shutdown\n"
}

have_update_connectivity() {
  local hosts=(mesu.apple.com swscan.apple.com swcdn.apple.com)
  local host
  for host in "${hosts[@]}"; do
    curl --fail --silent --head --location --connect-timeout 3 "https://${host}" >/dev/null 2>&1 && return 0
  done
  return 1
}

restart_required_in_log() {
  grep -qiE 'restart (required|needed)|requires .*restart|must .*restart|reboot' "$LOG"
}

parse_args() {
  while (( $# > 0 )); do
    case "$1" in
      --check-only)
        CHECK_ONLY=1
        shift
        ;;
      --yes)
        ASSUME_YES=1
        shift
        ;;
      --reboot-minutes)
        [[ $# -ge 2 ]] || {
          printf "--reboot-minutes requires a number\n" >&2
          exit 1
        }
        REBOOT_MINUTES="$2"
        shift 2
        ;;
      --reboot-minutes=*)
        REBOOT_MINUTES="${1#*=}"
        shift
        ;;
      --help|-h)
        usage
        exit 0
        ;;
      *)
        printf "Unknown option: %s\n" "$1" >&2
        usage >&2
        exit 1
        ;;
    esac
  done

  [[ "$REBOOT_MINUTES" == <-> ]] || {
    printf "--reboot-minutes must be an integer\n" >&2
    exit 1
  }
}

get_last_updates() {
  local current_year line name ver dd mm yy year day_key
  current_year="$(/bin/date '+%Y')"

  printf "%s\n" "$(
    /usr/sbin/softwareupdate --history 2>/dev/null \
    | perl -CSD -pe 's/\x{00A0}/ /g; s/[ \t]+/ /g' \
    | while IFS= read -r line || [[ -n "$line" ]]; do
        [[ -z "$line" ]] && continue
        [[ "$line" == Display\ Name* ]] && continue
        [[ "$line" == -* ]] && continue
        [[ "$line" != macOS* && "$line" != Mac\ OS* ]] && continue

        if [[ "$line" =~ ([0-9]{1,2})[./]([0-9]{1,2})[./]([0-9]{4}) ]]; then
          dd="${match[1]}"
          mm="${match[2]}"
          yy="${match[3]}"
          year="$yy"
          day_key="$(printf '%04d%02d%02d' "$yy" "$mm" "$dd")"
        else
          continue
        fi

        local pre="${line%%, [0-9][0-9]:[0-9][0-9]:[0-9][0-9]*}"
        ver="${pre##* }"
        name="${pre% $ver}"
        name="${name//  / }"

        [[ "$ver" == [0-9]* ]] || continue
        printf '%s|%s|%s|%s\n' "$day_key" "$year" "$name" "$ver"
      done \
    | sort -r \
    | {
        local last_year="" first_current=1 rec y n v
        if ! IFS= read -r rec; then
          printf "No recent macOS updates found.\n"
          exit 0
        fi
        while :; do
          rec="${rec#*|}"
          y="${rec%%|*}"; rec="${rec#*|}"
          n="${rec%%|*}"; rec="${rec#*|}"
          v="$rec"

          if [[ "$y" == "$current_year" ]]; then
            if (( first_current )); then
              print "$y  (current)"
              print "  - $n $v"
              first_current=0
            else
              print "  - $n $v"
            fi
          else
            if [[ "$y" != "$last_year" ]]; then
              [[ -n "$last_year" ]] && print ""
              print "$y"
              print "  - $n $v"
            else
              print "  - $n $v"
            fi
          fi
          last_year="$y"
          IFS= read -r rec || break
        done
      }
  )"
}

main() {
  parse_args "$@"
  trap cleanup EXIT INT TERM

  require_command curl
  require_command perl
  require_command softwareupdate
  require_command grep
  require_command tee

  printf "\n----------------------------------------\n"
  printf " macOS System Update Utility\n"
  printf " Version: %s\n" "$VERSION"
  printf " Date:    %s\n" "$NOW"
  printf " Log:     %s\n" "$LOG"
  printf "----------------------------------------\n"
  printf " Recently installed macOS updates:\n\n"
  get_last_updates
  printf "\n----------------------------------------\n\n"

  section "Checking Apple servers"
  have_update_connectivity || {
    printf "Cannot reach Apple update servers.\n"
    exit 2
  }

  section "Checking for updates"
  local list_out list_code
  set +e
  list_out="$(/usr/sbin/softwareupdate -l 2>&1)"
  list_code="$?"
  set -e
  printf "%s\n" "$list_out" | tee "$LOG"
  if (( list_code != 0 )) && ! printf '%s' "$list_out" | grep -qiE "No new software available|No updates available"; then
    printf "\nsoftwareupdate failed while listing updates (code %s).\nLog: %s\n" "$list_code" "$LOG"
    exit "$list_code"
  fi
  if printf '%s' "$list_out" | grep -qiE "No new software available|No updates available"; then
    printf "\nNo updates available.\nLog: %s\n" "$LOG"
    exit 0
  fi

  if (( CHECK_ONLY )); then
    printf "\nCheck-only mode enabled. No updates were installed.\nLog: %s\n" "$LOG"
    exit 0
  fi

  if (( ASSUME_YES == 0 )); then
    prompt_yes_no $'\nInstall all listed updates now? [y/N] ' "N" || {
      printf "Installation cancelled.\nLog: %s\n" "$LOG"
      exit 0
    }
  fi

  section "Validating sudo"
  require_command sudo
  start_sudo_keepalive

  section "Installing updates"
  printf "Installing, full log -> %s\n" "$LOG"

  set +e
  sudo /usr/sbin/softwareupdate --install --all --force --verbose >>"$LOG" 2>&1 &
  local pid="$!"
  spinner "$pid" "Installing updates..."
  wait "$pid"
  local code="$?"
  set -e

  section "Done"
  if [[ "$code" -eq 0 ]]; then
    printf "Success.\n"
  else
    printf "Failed (code %s)\n" "$code"
  fi

  if restart_required_in_log; then
    if (( ASSUME_YES )); then
      schedule_graceful_reboot "$REBOOT_MINUTES"
    else
      prompt_yes_no "$(printf '\nRestart required.\nSchedule in %s minute(s)? [Y/n] ' "$REBOOT_MINUTES")" "Y" && schedule_graceful_reboot "$REBOOT_MINUTES"
    fi
  else
    printf "No restart needed.\n"
  fi

  printf "\nLog: %s\n" "$LOG"
  exit "$code"
}

main "$@"
