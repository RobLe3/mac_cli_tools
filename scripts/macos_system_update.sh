#!/bin/zsh
#
# File: macos_system_update_v1.27.sh
# Name: macOS System Update Script
# Version: 1.27
# Date: 2025-11-10
# Author: Madame Calix
#
# Purpose:
# This script checks for macOS system updates, shows a clean
# dashboard of previously installed macOS versions grouped by year,
# verifies update server connectivity, lists available updates,
# installs them automatically if present, and schedules a graceful
# restart when needed.
#
# The dashboard output is designed to be compact and readable.
# It filters out items that are not macOS system updates
# (for example Safari or Command Line Tools) and normalizes
# layout inconsistencies in the update history. This ensures
# that the displayed installed updates are shown in a consistent,
# chronological, year based format.
#
# Example of dashboard output:
#   2025 (current)
#   └─ macOS Tahoe 26.1
#      macOS Tahoe 26.0.1
#      macOS Tahoe 26
#      macOS Sequoia 15.6.1
#   2024
#   └─ macOS Sequoia 15.0
#
# Language output is forced to English for predictable parsing.

set -euo pipefail
{ set +x +v 2>/dev/null || true; }  # silence inherited tracing

export LANG=C
export LC_ALL=C

VERSION="1.27"
NOW="$(/bin/date '+%Y-%m-%d %H:%M:%S')"
LOG="/tmp/macos_update_$(/bin/date +%Y%m%d_%H%M%S).log"

section() { printf "\n==> %s\n" "$1"; }

spinner() {
  local pid=$1; shift
  local msg="${*:-Processing updates...}"
  local frames=('|' '/' '-' '\')
  local i=0 cols
  cols="$(tput cols 2>/dev/null || echo 80)"
  while kill -0 "$pid" 2>/dev/null; do
    printf "\r[%s] %s" "${frames[i]}" "$msg"
    (( i = (i + 1) % 4 ))
    sleep 0.1
  done
  printf "\r%*s\r" "$cols" ""
}

schedule_graceful_reboot() {
  local m="${1:-2}"
  local note="Updates installed, rebooting in $m minute(s). Save work!"
  printf "Scheduling reboot in %s minute(s)...\n" "$m"
  osascript -e "display dialog \"$note\" buttons {\"OK\"} with icon caution giving up after 10" >/dev/null 2>&1 || true
  sudo /sbin/shutdown -r +"$m" "$note" && printf "Reboot scheduled. Cancel with: sudo killall shutdown\n"
}

have_update_connectivity() {
  local hosts=(mesu.apple.com swscan.apple.com swcdn.apple.com)
  for h in "${hosts[@]}"; do
    curl --silent --head --connect-timeout 3 "https://$h" >/dev/null 2>&1 && return 0
  done
  return 1
}

# zsh only, handles NBSP, locale, spacing, time suffix
get_last_updates() {
  local current_year; current_year="$(/bin/date '+%Y')"
  local line name ver dd mm yy year d

  printf "%s\n" "$(
    /usr/sbin/softwareupdate --history 2>/dev/null \
    | perl -CSD -pe 's/\x{00A0}/ /g; s/[ \t]+/ /g' \
    | while IFS= read -r line || [[ -n "$line" ]]; do
        [[ -z "$line" ]] && continue
        [[ "$line" == Display\ Name* ]] && continue
        [[ "$line" == -* ]] && continue

        [[ "$line" != macOS* && "$line" != Mac\ OS* ]] && continue

        if [[ "$line" =~ ([0-9]{1,2})[./]([0-9]{1,2})[./]([0-9]{4}) ]]; then
          dd="${match[1]}"; mm="${match[2]}"; yy="${match[3]}"
          year="$yy"
          d="$(printf '%04d%02d%02d' "$yy" "$mm" "$dd")"
        else
          continue
        fi

        # Strip trailing ", HH:MM:SS" if present
        local pre="${line%%, [0-9][0-9]:[0-9][0-9]:[0-9][0-9]*}"
        ver="${pre##* }"
        name="${pre% $ver}"
        name="${name//  / }"

        [[ "$ver" != [0-9]* ]] && continue

        printf '%s|%s|%s|%s\n' "$d" "$year" "$name" "$ver"
      done \
    | sort -r \
    | {
        local last_year="" first_of_curr=1 rec key y n v
        if ! IFS= read -r rec; then
          printf "No recent macOS updates found.\n"
          exit 0
        fi
        while :; do
          key="${rec%%|*}"; rec="${rec#*|}"
          y="${rec%%|*}";  rec="${rec#*|}"
          n="${rec%%|*}";  v="${rec#*|}"

          if [[ "$y" == "$current_year" ]]; then
            if (( first_of_curr )); then
              print "$y  (current)"
              print "└─ $n $v"
              first_of_curr=0
            else
              print "   $n $v"
            fi
          else
            if [[ "$y" != "$last_year" ]]; then
              [[ -n "$last_year" ]] && print ""
              print "$y"
              print "└─ $n $v"
            else
              print "   $n $v"
            fi
          fi
          last_year="$y"
          IFS= read -r rec || break
        done
      }
  )"
}

# ----------------------------
# Dashboard
# ----------------------------
printf "\n----------------------------------------\n"
printf " macOS System Update Utility\n"
printf " Version: %s\n" "$VERSION"
printf " Date:    %s\n" "$NOW"
printf " Log:     %s\n" "$LOG"
printf "----------------------------------------\n"
printf " Recently installed macOS updates:\n\n"
get_last_updates
printf "\n----------------------------------------\n\n"

# ----------------------------
# Main flow
# ----------------------------
section "Validating sudo"
sudo -v || { printf "Sudo failed.\n"; exit 1; }
{ while true; do sleep 30; sudo -n true 2>/dev/null || exit; done } >/dev/null 2>&1 &

section "Checking Apple servers"
have_update_connectivity || { printf "Cannot reach Apple servers.\n"; exit 2; }

section "Checking for updates"
LIST_OUT="$(/usr/sbin/softwareupdate -l 2>&1 | tee "$LOG")"
if printf '%s' "$LIST_OUT" | grep -qiE "No new software available|No updates available"; then
  printf "No updates available.\n\nLog: %s\n" "$LOG"
  exit 0
fi

section "Installing updates"
printf "Installing, full log → %s\n" "$LOG"
sudo /usr/sbin/softwareupdate --install --all --restart --force --verbose >>"$LOG" 2>&1 &
pid=$!
spinner "$pid" "Installing updates..."
wait "$pid"; code=$?

section "Done"
if [[ $code -eq 0 ]]; then
  printf "Success.\n"
else
  printf "Failed (code %s)\n" "$code"
fi

if grep -qiE "restart|Restart" "$LOG"; then
  printf "\nRestart required.\nSchedule in 2 minutes? [Y/n] "
  read -rk 1 ans || ans="Y"; printf "\n"
  [[ "$ans" != [Nn] ]] && schedule_graceful_reboot 2
else
  printf "No restart needed.\n"
fi

printf "\nLog: %s\n" "$LOG"
exit $code
