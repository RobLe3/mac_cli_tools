#!/usr/bin/env zsh
# macbook_usage_dashboard.zsh
# Version: 4.1
# Date: 2026-03-12
#
# Catalog coverage:
# - MacBook line through 2017
# - MacBook Air line through M5 (2026)
# - MacBook Pro line through M5 Pro / M5 Max (2026)
#
# Primary research sources used to update the catalog:
# - https://support.apple.com/en-us/108052
# - https://support.apple.com/en-us/108054
# - https://support.apple.com/en-us/108053

setopt EXTENDED_GLOB

export LANG=C
export LC_ALL=C

VERSION="4.1"
TIMESTAMP="$(date '+%Y-%m-%d %H:%M:%S')"
CURRENT_YEAR="$(date '+%Y')"
OUTPUT_FILE="${HOME}/mac-cli-tools-logs/macbook_usage_dashboard.txt"
PROFILE_OVERRIDE=""
USE_COLOR=1
SHOW_TECHNICAL=0

typeset -ga GENERATION_ROWS IDENTIFIER_RULES HEAVY_SIGNALS TYPICAL_SIGNALS
typeset -ga HEAVY_FOUND TYPICAL_FOUND PROFILE_REASONS UPGRADE_REASONS
typeset -ga WHY_LINES HOW_LINES
typeset -gA GEN_ORDER GEN_FAMILY GEN_YEAR GEN_LABEL GEN_CHIP GEN_TIER GEN_BEST_FOR GEN_NOTES

MODEL_NAME=""
MODEL_IDENTIFIER=""
CHIP=""
RAM_GB=0
LOGICAL_CORES=0
PHYSICAL_CORES=0
SERIAL_NUMBER=""
SERIAL_DISPLAY=""
OS_VERSION=""
LOAD_1M="0.00"
LOAD_5M="0.00"
LOAD_15M="0.00"
CPU_LOAD_RATIO="0.00"
DISK_TOTAL_GB=0
DISK_FREE_GB=0
DISK_FREE_PCT=0
MEMORY_FREE_PCT="N/A"
MEMORY_PAGEOUTS="N/A"
SWAP_USED_GB="0.00"
BATTERY_PRESENT="no"
BATTERY_CHARGE_PCT="N/A"
BATTERY_CYCLE_COUNT="N/A"
BATTERY_CONDITION="N/A"
BATTERY_CAPACITY_MAH="N/A"

CURRENT_GENERATION_KEY=""
CURRENT_GENERATION_LABEL=""
CURRENT_TRACK_FAMILY=""
CURRENT_TRACK_LATEST_KEY=""
CURRENT_TRACK_LATEST_LABEL=""
CURRENT_TRACK_GAP=0
CURRENT_MODEL_AGE="unknown"
CURRENT_IS_LATEST=0

USAGE_SCORE=0
USAGE_PROFILE="typical"
PROFILE_SOURCE="objective signals"
UPGRADE_SCORE=0
UPGRADE_STATUS="monitor"
UPGRADE_ACTION="Monitor"

RECOMMENDATION_HEADLINE=""
RECOMMENDATION_MIN=""
RECOMMENDATION_BEST=""
RECOMMENDATION_NOTE=""
LAYPERSON_SUMMARY=""
WHAT_NEEDS=""
WHAT_COULD=""
STRETCH_IT=""
FOLLOWUP_TIMELINE=""
FOLLOWUP_NOTE=""

colorize() {
  local code="$1"
  local text="$2"
  if (( USE_COLOR )); then
    printf "\033[%sm%s\033[0m" "$code" "$text"
  else
    printf "%s" "$text"
  fi
}

bold() { colorize "1" "$1"; }
red() { colorize "31" "$1"; }
green() { colorize "32" "$1"; }
yellow() { colorize "33" "$1"; }
blue() { colorize "34" "$1"; }
magenta() { colorize "35" "$1"; }
cyan() { colorize "36" "$1"; }

divider() {
  echo "$(cyan "────────────────────────────────────────────────────────")"
}

header() {
  echo ""
  echo "$(bold "$1")"
  divider
}

section() {
  echo ""
  echo "$(blue "$1")"
}

usage() {
  cat <<'EOF'
Usage: macbook_usage_dashboard.zsh [options]

Options:
  --profile light|typical|heavy   Override the auto-detected usage profile.
  --output /path/to/file          Write the plain-text report to a custom path.
  --technical                     Include raw metrics and local detection details.
  --no-color                      Disable ANSI color output.
  --help                          Show this help text.
EOF
}

parse_args() {
  while (( $# > 0 )); do
    case "$1" in
      --profile)
        [[ $# -ge 2 ]] || {
          echo "--profile requires light, typical, or heavy" >&2
          exit 1
        }
        PROFILE_OVERRIDE="$2"
        shift 2
        ;;
      --profile=*)
        PROFILE_OVERRIDE="${1#*=}"
        shift
        ;;
      --output)
        [[ $# -ge 2 ]] || {
          echo "--output requires a path" >&2
          exit 1
        }
        OUTPUT_FILE="$2"
        shift 2
        ;;
      --output=*)
        OUTPUT_FILE="${1#*=}"
        shift
        ;;
      --technical)
        SHOW_TECHNICAL=1
        shift
        ;;
      --no-color)
        USE_COLOR=0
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

  if [[ ! -t 1 || -n "${NO_COLOR:-}" ]]; then
    USE_COLOR=0
  fi

  case "$PROFILE_OVERRIDE" in
    ""|light|typical|heavy) ;;
    *)
      echo "Invalid profile override: $PROFILE_OVERRIDE" >&2
      exit 1
      ;;
  esac
}

float_ge() {
  awk -v left="$1" -v right="$2" 'BEGIN { exit (left >= right) ? 0 : 1 }'
}

float_gt() {
  awk -v left="$1" -v right="$2" 'BEGIN { exit (left > right) ? 0 : 1 }'
}

mask_serial() {
  local serial="$1"
  if [[ -z "$serial" || "$serial" == "N/A" ]]; then
    echo "N/A"
  elif (( ${#serial} <= 4 )); then
    echo "$serial"
  else
    echo "***${serial: -4}"
  fi
}

has_entry() {
  local value="$1"
  shift
  local -a existing=("$@")
  local item
  for item in "${existing[@]}"; do
    [[ "$item" == "$value" ]] && return 0
  done
  return 1
}

init_catalog() {
  GENERATION_ROWS=(
    "macbook-2015-intel|1|MacBook|2015|MacBook (Retina, 12-inch, Early 2015)|Intel Core M|1|light|Smallest legacy MacBook generation."
    "macbook-2016-intel|2|MacBook|2016|MacBook (Retina, 12-inch, Early 2016)|Intel Core m3/m5/m7|1|light|Second 12-inch MacBook revision."
    "macbook-2017-intel|3|MacBook|2017|MacBook (Retina, 12-inch, 2017)|Intel Core m3/i5/i7|2|light|Final plain MacBook generation."
    "air-2015-2017-intel|4|MacBook Air|2015|MacBook Air (2015-2017 Intel design)|Intel Core i5/i7|1|light|Broadwell-era wedge Airs."
    "pro-2015-intel|5|MacBook Pro|2015|MacBook Pro (2015 Intel generation)|Intel Core i5/i7|2|typical|Last pre-Touch Bar Pro generation."
    "pro-2016-intel-13-base|6|MacBook Pro|2016|MacBook Pro 13-inch (2016, Two Thunderbolt 3 ports)|Intel Core i5/i7|2|typical|Entry 13-inch Touch Bar-era platform."
    "pro-2016-intel-13-high|7|MacBook Pro|2016|MacBook Pro 13-inch (2016, Four Thunderbolt 3 ports)|Intel Core i5/i7|3|typical|Higher-end 13-inch Intel Pro."
    "pro-2016-intel-15|8|MacBook Pro|2016|MacBook Pro 15-inch (2016)|Intel Core i7|4|heavy|First Touch Bar 15-inch generation."
    "air-2018-intel|9|MacBook Air|2018|MacBook Air (Retina, 13-inch, 2018)|Intel Core i5|2|light|First Retina Air."
    "pro-2017-intel-13-base|10|MacBook Pro|2017|MacBook Pro 13-inch (2017, Two Thunderbolt 3 ports)|Intel Core i5/i7|2|typical|Refined base 13-inch Intel Pro."
    "pro-2017-intel-13-high|11|MacBook Pro|2017|MacBook Pro 13-inch (2017, Four Thunderbolt 3 ports)|Intel Core i5/i7|3|typical|Refined high-end 13-inch Intel Pro."
    "pro-2017-intel-15|12|MacBook Pro|2017|MacBook Pro 15-inch (2017)|Intel Core i7|4|heavy|Final pre-2018 15-inch Intel Pro."
    "air-2019-intel|13|MacBook Air|2019|MacBook Air (Retina, 13-inch, 2019)|Intel Core i5|2|light|Adds True Tone to Retina Air."
    "pro-2018-2019-intel-13-high|14|MacBook Pro|2018|MacBook Pro 13-inch (2018-2019, Four Thunderbolt 3 ports)|Intel Core i5/i7|4|typical|Quad-core Intel 13-inch Pro generation."
    "pro-2018-2019-intel-15|15|MacBook Pro|2018|MacBook Pro 15-inch (2018-2019)|Intel Core i7/i9|5|heavy|High-core Intel 15-inch Pro generation."
    "pro-2019-intel-13-base|16|MacBook Pro|2019|MacBook Pro 13-inch (2019, Two Thunderbolt 3 ports)|Intel Core i5/i7|3|typical|Base 13-inch before the 2020 refresh."
    "pro-2019-intel-16|17|MacBook Pro|2019|MacBook Pro 16-inch (2019)|Intel Core i7/i9|5|heavy|Final large Intel MacBook Pro before Apple Silicon."
    "air-2020-intel|18|MacBook Air|2020|MacBook Air (Retina, 13-inch, 2020 Intel)|Intel Core i3/i5/i7|2|light|Last Intel Air."
    "pro-2020-intel-13-base|19|MacBook Pro|2020|MacBook Pro 13-inch (2020, Two Thunderbolt 3 ports)|Intel Core i5/i7|3|typical|Final base Intel 13-inch Pro."
    "pro-2020-intel-13-high|20|MacBook Pro|2020|MacBook Pro 13-inch (2020, Four Thunderbolt 3 ports)|Intel Core i5/i7|4|typical|Final high-end Intel 13-inch Pro."
    "air-2020-m1|21|MacBook Air|2020|MacBook Air (M1 generation, 2020)|Apple M1|4|typical|First Apple Silicon Air."
    "pro-2020-13-m1|22|MacBook Pro|2020|MacBook Pro 13-inch (M1 generation, 2020)|Apple M1|4|typical|First Apple Silicon Pro."
    "pro-2021-14-16-m1-pro-max|23|MacBook Pro|2021|MacBook Pro 14-inch / 16-inch (M1 Pro / M1 Max, 2021)|Apple M1 Pro / M1 Max|7|heavy|Large jump in sustained performance."
    "air-2022-2023-m2|24|MacBook Air|2022|MacBook Air (M2 generation, 2022-2023)|Apple M2|5|typical|Includes 13-inch and later 15-inch M2 Airs."
    "pro-2022-13-m2|25|MacBook Pro|2022|MacBook Pro 13-inch (M2 generation, 2022)|Apple M2|5|typical|Final Touch Bar MacBook Pro."
    "pro-2023-14-16-m2-pro-max|26|MacBook Pro|2023|MacBook Pro 14-inch / 16-inch (M2 Pro / M2 Max, 2023)|Apple M2 Pro / M2 Max|8|heavy|More CPU/GPU headroom than M1 Pro/Max."
    "pro-2023-14-base-m3|27|MacBook Pro|2023|MacBook Pro 14-inch (M3 generation, 2023)|Apple M3|6|typical|Base 14-inch Pro tier."
    "pro-2023-14-16-m3-pro-max|28|MacBook Pro|2023|MacBook Pro 14-inch / 16-inch (M3 Pro / M3 Max, 2023)|Apple M3 Pro / M3 Max|8|heavy|Higher sustained performance and memory ceilings."
    "air-2024-m3|29|MacBook Air|2024|MacBook Air (M3 generation, 2024)|Apple M3|6|typical|Faster Air generation with dual external display support."
    "pro-2024-14-base-m4|30|MacBook Pro|2024|MacBook Pro 14-inch (M4 generation, 2024)|Apple M4|7|typical|Base Pro moves to M4."
    "pro-2024-14-16-m4-pro-max|31|MacBook Pro|2024|MacBook Pro 14-inch / 16-inch (M4 Pro / M4 Max, 2024)|Apple M4 Pro / M4 Max|9|heavy|Current high-end 2024 Pro generation."
    "air-2025-m4|32|MacBook Air|2025|MacBook Air (M4 generation, 2025)|Apple M4|7|typical|M4 Air refresh."
    "pro-2025-14-base-m5|33|MacBook Pro|2025|MacBook Pro 14-inch (M5 generation, 2025)|Apple M5|8|typical|Base 14-inch Pro on M5."
    "air-2026-m5|34|MacBook Air|2026|MacBook Air (M5 generation, 2026)|Apple M5|8|typical|Latest-known Air generation in this catalog."
    "pro-2026-14-16-m5-pro-max|35|MacBook Pro|2026|MacBook Pro 14-inch / 16-inch (M5 Pro / M5 Max, 2026)|Apple M5 Pro / M5 Max|10|heavy|Latest-known Pro generation in this catalog."
  )

  IDENTIFIER_RULES=(
    "MacBook8,*|macbook-2015-intel"
    "MacBook9,*|macbook-2016-intel"
    "MacBook10,*|macbook-2017-intel"
    "MacBookAir7,*|air-2015-2017-intel"
    "MacBookAir8,1|air-2018-intel"
    "MacBookAir8,2|air-2019-intel"
    "MacBookAir9,1|air-2020-intel"
    "MacBookAir10,1|air-2020-m1"
    "MacBookPro11,*|pro-2015-intel"
    "MacBookPro12,1|pro-2015-intel"
    "MacBookPro13,1|pro-2016-intel-13-base"
    "MacBookPro13,2|pro-2016-intel-13-high"
    "MacBookPro13,3|pro-2016-intel-15"
    "MacBookPro14,1|pro-2017-intel-13-base"
    "MacBookPro14,2|pro-2017-intel-13-high"
    "MacBookPro14,3|pro-2017-intel-15"
    "MacBookPro15,1|pro-2018-2019-intel-15"
    "MacBookPro15,2|pro-2018-2019-intel-13-high"
    "MacBookPro15,3|pro-2018-2019-intel-15"
    "MacBookPro15,4|pro-2019-intel-13-base"
    "MacBookPro16,1|pro-2019-intel-16"
    "MacBookPro16,4|pro-2019-intel-16"
    "MacBookPro16,2|pro-2020-intel-13-high"
    "MacBookPro16,3|pro-2020-intel-13-base"
    "MacBookPro17,1|pro-2020-13-m1"
    "MacBookPro18,*|pro-2021-14-16-m1-pro-max"
  )

  HEAVY_SIGNALS=(
    "app|/Applications/Xcode.app|Xcode"
    "app|/Applications/Docker.app|Docker Desktop"
    "app|/Applications/Parallels Desktop.app|Parallels Desktop"
    "app|/Applications/VMware Fusion.app|VMware Fusion"
    "app|/Applications/Final Cut Pro.app|Final Cut Pro"
    "app|/Applications/Logic Pro.app|Logic Pro"
    "app|/Applications/DaVinci Resolve.app|DaVinci Resolve"
    "app|/Applications/Blender.app|Blender"
    "app|/Applications/Android Studio.app|Android Studio"
    "cmd|ollama|ollama"
  )

  TYPICAL_SIGNALS=(
    "app|/Applications/Visual Studio Code.app|Visual Studio Code"
    "app|/Applications/Sublime Text.app|Sublime Text"
    "app|/Applications/Google Chrome.app|Google Chrome"
    "app|/Applications/Firefox.app|Firefox"
    "app|/Applications/Slack.app|Slack"
    "app|/Applications/zoom.us.app|Zoom"
    "app|/Applications/Microsoft Teams.app|Microsoft Teams"
    "app|/Applications/Notion.app|Notion"
    "app|/Applications/Figma.app|Figma"
  )

  local row key order family year label chip tier best_for notes
  for row in "${GENERATION_ROWS[@]}"; do
    IFS='|' read -r key order family year label chip tier best_for notes <<< "$row"
    GEN_ORDER[$key]="$order"
    GEN_FAMILY[$key]="$family"
    GEN_YEAR[$key]="$year"
    GEN_LABEL[$key]="$label"
    GEN_CHIP[$key]="$chip"
    GEN_TIER[$key]="$tier"
    GEN_BEST_FOR[$key]="$best_for"
    GEN_NOTES[$key]="$notes"
  done
}

collect_system_facts() {
  local hardware_data power_data load_blob swap_line swap_value swap_unit

  hardware_data="$(system_profiler SPHardwareDataType 2>/dev/null)"
  power_data="$(system_profiler SPPowerDataType 2>/dev/null)"

  MODEL_NAME="$(printf '%s\n' "$hardware_data" | awk -F': ' '/Model Name/ {print $2; exit}')"
  MODEL_IDENTIFIER="$(printf '%s\n' "$hardware_data" | awk -F': ' '/Model Identifier/ {print $2; exit}')"
  CHIP="$(printf '%s\n' "$hardware_data" | awk -F': ' '/Chip/ {print $2; exit}')"
  [[ -z "$CHIP" ]] && CHIP="$(printf '%s\n' "$hardware_data" | awk -F': ' '/Processor Name/ {print $2; exit}')"
  [[ -z "$CHIP" ]] && CHIP="Unknown"

  PHYSICAL_CORES="$(printf '%s\n' "$hardware_data" | awk -F': ' '/Total Number of Cores/ {print $2; exit}' | awk '{print $1}')"
  [[ -z "$PHYSICAL_CORES" ]] && PHYSICAL_CORES=0
  LOGICAL_CORES="$PHYSICAL_CORES"
  if printf '%s\n' "$hardware_data" | grep -q "Hyper-Threading Technology: Enabled"; then
    if [[ "$PHYSICAL_CORES" == <-> ]] && (( PHYSICAL_CORES > 0 )); then
      LOGICAL_CORES=$(( PHYSICAL_CORES * 2 ))
    fi
  fi

  RAM_GB="$(printf '%s\n' "$hardware_data" | awk -F': ' '/Memory/ {gsub(/[^0-9.]/, "", $2); printf "%.0f", $2; exit}')"
  [[ -z "$RAM_GB" ]] && RAM_GB=0

  SERIAL_NUMBER="$(printf '%s\n' "$hardware_data" | awk -F': ' '/Serial Number/ {print $2; exit}')"
  [[ -z "$SERIAL_NUMBER" ]] && SERIAL_NUMBER="N/A"
  SERIAL_DISPLAY="$(mask_serial "$SERIAL_NUMBER")"
  OS_VERSION="$(sw_vers -productVersion 2>/dev/null)"
  [[ -z "$OS_VERSION" ]] && OS_VERSION="N/A"

  load_blob="$(uptime | awk -F'load averages?: ' '{print $2}')"
  LOAD_1M="$(printf '%s\n' "$load_blob" | awk '{gsub(/,/, "", $1); print $1; exit}')"
  LOAD_5M="$(printf '%s\n' "$load_blob" | awk '{gsub(/,/, "", $2); print $2; exit}')"
  LOAD_15M="$(printf '%s\n' "$load_blob" | awk '{gsub(/,/, "", $3); print $3; exit}')"
  [[ -z "$LOAD_1M" ]] && LOAD_1M="0.00"
  [[ -z "$LOAD_5M" ]] && LOAD_5M="0.00"
  [[ -z "$LOAD_15M" ]] && LOAD_15M="0.00"
  CPU_LOAD_RATIO="$(awk -v load="$LOAD_1M" -v cores="$LOGICAL_CORES" 'BEGIN { if (cores > 0) printf "%.2f", load / cores; else print "0.00" }')"

  read -r DISK_TOTAL_GB DISK_FREE_GB DISK_FREE_PCT <<< "$(df -kP / | awk 'NR==2 {printf "%.0f %.0f %.0f", $2/1024/1024, $4/1024/1024, ($4/$2)*100}')"

  local memory_pressure_data
  memory_pressure_data="$(memory_pressure 2>/dev/null)"
  MEMORY_FREE_PCT="$(printf '%s\n' "$memory_pressure_data" | awk -F': ' '/System-wide memory free percentage/ {gsub(/%/, "", $2); print $2; exit}')"
  [[ -z "$MEMORY_FREE_PCT" ]] && MEMORY_FREE_PCT="N/A"
  MEMORY_PAGEOUTS="$(printf '%s\n' "$memory_pressure_data" | awk -F': ' '/Pageouts/ {gsub(/[^0-9]/, "", $2); print $2; exit}')"
  [[ -z "$MEMORY_PAGEOUTS" ]] && MEMORY_PAGEOUTS="N/A"

  swap_line="$(sysctl vm.swapusage 2>/dev/null)"
  if [[ -n "$swap_line" ]]; then
    read -r swap_value swap_unit <<< "$(printf '%s\n' "$swap_line" | sed -E 's/.*used = ([0-9.]+)([MGT]).*/\1 \2/')"
    case "$swap_unit" in
      T) SWAP_USED_GB="$(awk -v value="$swap_value" 'BEGIN { printf "%.2f", value * 1024 }')" ;;
      G) SWAP_USED_GB="$(awk -v value="$swap_value" 'BEGIN { printf "%.2f", value }')" ;;
      M) SWAP_USED_GB="$(awk -v value="$swap_value" 'BEGIN { printf "%.2f", value / 1024 }')" ;;
      *) SWAP_USED_GB="0.00" ;;
    esac
  else
    SWAP_USED_GB="0.00"
  fi

  BATTERY_CHARGE_PCT="$(pmset -g batt 2>/dev/null | awk -F'; *' 'NR==2 {gsub(/.*\t/, "", $1); gsub(/%/, "", $1); print $1; exit}')"
  if [[ -n "$BATTERY_CHARGE_PCT" ]]; then
    BATTERY_PRESENT="yes"
  else
    BATTERY_PRESENT="no"
    BATTERY_CHARGE_PCT="N/A"
  fi

  BATTERY_CYCLE_COUNT="$(printf '%s\n' "$power_data" | awk -F': ' '/Cycle Count/ {print $2; exit}')"
  [[ -z "$BATTERY_CYCLE_COUNT" ]] && BATTERY_CYCLE_COUNT="N/A"
  BATTERY_CONDITION="$(printf '%s\n' "$power_data" | awk -F': ' '/Condition/ {print $2; exit}')"
  [[ -z "$BATTERY_CONDITION" ]] && BATTERY_CONDITION="N/A"
  BATTERY_CAPACITY_MAH="$(printf '%s\n' "$power_data" | awk -F': ' '/Full Charge Capacity \(mAh\)/ {print $2; exit}')"
  [[ -z "$BATTERY_CAPACITY_MAH" ]] && BATTERY_CAPACITY_MAH="N/A"
}

resolve_generation_key() {
  local rule pattern key
  CURRENT_GENERATION_KEY=""

  for rule in "${IDENTIFIER_RULES[@]}"; do
    IFS='|' read -r pattern key <<< "$rule"
    if [[ "$MODEL_IDENTIFIER" == ${~pattern} ]]; then
      CURRENT_GENERATION_KEY="$key"
      break
    fi
  done

  if [[ -z "$CURRENT_GENERATION_KEY" ]]; then
    if [[ "$MODEL_NAME" == "MacBook Air" ]]; then
      if [[ "$CHIP" == *"M5"* ]]; then
        CURRENT_GENERATION_KEY="air-2026-m5"
      elif [[ "$CHIP" == *"M4"* ]]; then
        CURRENT_GENERATION_KEY="air-2025-m4"
      elif [[ "$CHIP" == *"M3"* ]]; then
        CURRENT_GENERATION_KEY="air-2024-m3"
      elif [[ "$CHIP" == *"M2"* ]]; then
        CURRENT_GENERATION_KEY="air-2022-2023-m2"
      elif [[ "$CHIP" == *"M1"* ]]; then
        CURRENT_GENERATION_KEY="air-2020-m1"
      elif [[ "$CHIP" == *"Intel"* ]]; then
        CURRENT_GENERATION_KEY="air-2015-2017-intel"
      fi
    elif [[ "$MODEL_NAME" == "MacBook Pro" ]]; then
      if [[ "$CHIP" == *"M5 Pro"* || "$CHIP" == *"M5 Max"* ]]; then
        CURRENT_GENERATION_KEY="pro-2026-14-16-m5-pro-max"
      elif [[ "$CHIP" == *"Apple M5"* ]]; then
        CURRENT_GENERATION_KEY="pro-2025-14-base-m5"
      elif [[ "$CHIP" == *"M4 Pro"* || "$CHIP" == *"M4 Max"* ]]; then
        CURRENT_GENERATION_KEY="pro-2024-14-16-m4-pro-max"
      elif [[ "$CHIP" == *"Apple M4"* ]]; then
        CURRENT_GENERATION_KEY="pro-2024-14-base-m4"
      elif [[ "$CHIP" == *"M3 Pro"* || "$CHIP" == *"M3 Max"* ]]; then
        CURRENT_GENERATION_KEY="pro-2023-14-16-m3-pro-max"
      elif [[ "$CHIP" == *"Apple M3"* ]]; then
        CURRENT_GENERATION_KEY="pro-2023-14-base-m3"
      elif [[ "$CHIP" == *"M2 Pro"* || "$CHIP" == *"M2 Max"* ]]; then
        CURRENT_GENERATION_KEY="pro-2023-14-16-m2-pro-max"
      elif [[ "$CHIP" == *"Apple M2"* ]]; then
        CURRENT_GENERATION_KEY="pro-2022-13-m2"
      elif [[ "$CHIP" == *"M1 Pro"* || "$CHIP" == *"M1 Max"* ]]; then
        CURRENT_GENERATION_KEY="pro-2021-14-16-m1-pro-max"
      elif [[ "$CHIP" == *"Apple M1"* ]]; then
        CURRENT_GENERATION_KEY="pro-2020-13-m1"
      elif [[ "$CHIP" == *"Intel"* ]]; then
        CURRENT_GENERATION_KEY="pro-2015-intel"
      fi
    elif [[ "$MODEL_NAME" == "MacBook" ]]; then
      if [[ "$CHIP" == *"Intel"* ]]; then
        CURRENT_GENERATION_KEY="macbook-2017-intel"
      fi
    fi
  fi

  if [[ -n "$CURRENT_GENERATION_KEY" ]]; then
    CURRENT_GENERATION_LABEL="${GEN_LABEL[$CURRENT_GENERATION_KEY]}"
    CURRENT_TRACK_FAMILY="${GEN_FAMILY[$CURRENT_GENERATION_KEY]}"
    case "$CURRENT_TRACK_FAMILY" in
      "MacBook Air") CURRENT_TRACK_LATEST_KEY="air-2026-m5" ;;
      "MacBook Pro") CURRENT_TRACK_LATEST_KEY="pro-2026-14-16-m5-pro-max" ;;
      "MacBook")
        if [[ "$USAGE_PROFILE" == "heavy" ]]; then
          CURRENT_TRACK_LATEST_KEY="pro-2026-14-16-m5-pro-max"
        else
          CURRENT_TRACK_LATEST_KEY="air-2026-m5"
        fi
        ;;
    esac
    CURRENT_TRACK_LATEST_LABEL="${GEN_LABEL[$CURRENT_TRACK_LATEST_KEY]}"
    CURRENT_TRACK_GAP=$(( GEN_ORDER[$CURRENT_TRACK_LATEST_KEY] - GEN_ORDER[$CURRENT_GENERATION_KEY] ))
    CURRENT_MODEL_AGE=$(( CURRENT_YEAR - GEN_YEAR[$CURRENT_GENERATION_KEY] ))
    if [[ "$CURRENT_GENERATION_KEY" == "$CURRENT_TRACK_LATEST_KEY" ]]; then
      CURRENT_IS_LATEST=1
    else
      CURRENT_IS_LATEST=0
    fi
  else
    CURRENT_GENERATION_LABEL="${MODEL_NAME} (${MODEL_IDENTIFIER:-unknown identifier})"
    CURRENT_TRACK_FAMILY="$MODEL_NAME"
    CURRENT_TRACK_LATEST_KEY=""
    CURRENT_TRACK_LATEST_LABEL="Unknown"
    CURRENT_TRACK_GAP=0
    CURRENT_MODEL_AGE="unknown"
    CURRENT_IS_LATEST=0
  fi
}

detect_tooling_signals() {
  HEAVY_FOUND=()
  TYPICAL_FOUND=()

  local entry kind target label
  for entry in "${HEAVY_SIGNALS[@]}"; do
    IFS='|' read -r kind target label <<< "$entry"
    case "$kind" in
      app)
        if [[ -d "$target" ]] && ! has_entry "$label" "${HEAVY_FOUND[@]}"; then
          HEAVY_FOUND+=("$label")
        fi
        ;;
      cmd)
        if command -v "$target" >/dev/null 2>&1 && ! has_entry "$label" "${HEAVY_FOUND[@]}"; then
          HEAVY_FOUND+=("$label")
        fi
        ;;
    esac
  done

  for entry in "${TYPICAL_SIGNALS[@]}"; do
    IFS='|' read -r kind target label <<< "$entry"
    case "$kind" in
      app)
        if [[ -d "$target" ]] && ! has_entry "$label" "${TYPICAL_FOUND[@]}"; then
          TYPICAL_FOUND+=("$label")
        fi
        ;;
      cmd)
        if command -v "$target" >/dev/null 2>&1 && ! has_entry "$label" "${TYPICAL_FOUND[@]}"; then
          TYPICAL_FOUND+=("$label")
        fi
        ;;
    esac
  done
}

detect_usage_profile() {
  USAGE_SCORE=0
  PROFILE_REASONS=()

  if (( ${#HEAVY_FOUND[@]} >= 2 )); then
    (( USAGE_SCORE += 3 ))
    PROFILE_REASONS+=("Multiple heavy-duty tools are installed (${HEAVY_FOUND[1]}, ${HEAVY_FOUND[2]}).")
  elif (( ${#HEAVY_FOUND[@]} == 1 )); then
    (( USAGE_SCORE += 2 ))
    PROFILE_REASONS+=("A heavy-duty tool is installed (${HEAVY_FOUND[1]}).")
  fi

  if (( ${#TYPICAL_FOUND[@]} >= 2 )); then
    (( USAGE_SCORE += 1 ))
    PROFILE_REASONS+=("Several everyday productivity or development tools are installed.")
  fi

  if (( RAM_GB >= 32 )); then
    (( USAGE_SCORE += 2 ))
    PROFILE_REASONS+=("Configured RAM is ${RAM_GB} GB, which usually points to sustained multitasking or pro work.")
  elif (( RAM_GB >= 16 )); then
    (( USAGE_SCORE += 1 ))
    PROFILE_REASONS+=("Configured RAM is ${RAM_GB} GB, above the light-use baseline.")
  fi

  if float_ge "$CPU_LOAD_RATIO" "1.00"; then
    (( USAGE_SCORE += 2 ))
    PROFILE_REASONS+=("1-minute load is ${CPU_LOAD_RATIO}x logical cores, which indicates sustained pressure right now.")
  elif float_ge "$CPU_LOAD_RATIO" "0.70"; then
    (( USAGE_SCORE += 1 ))
    PROFILE_REASONS+=("1-minute load is ${CPU_LOAD_RATIO}x logical cores, which suggests noticeable active workload.")
  fi

  if [[ "$MEMORY_FREE_PCT" != "N/A" ]]; then
    if (( MEMORY_FREE_PCT <= 30 )); then
      (( USAGE_SCORE += 2 ))
      PROFILE_REASONS+=("System-wide memory free percentage is ${MEMORY_FREE_PCT}%, so RAM pressure is real.")
    elif (( MEMORY_FREE_PCT <= 55 )); then
      (( USAGE_SCORE += 1 ))
      PROFILE_REASONS+=("System-wide memory free percentage is ${MEMORY_FREE_PCT}%, so headroom is moderate.")
    fi
  fi

  if float_ge "$SWAP_USED_GB" "2.00"; then
    (( USAGE_SCORE += 2 ))
    PROFILE_REASONS+=("Swap in use is ${SWAP_USED_GB} GB, which is a concrete sign that memory demand exceeds physical RAM.")
  elif float_ge "$SWAP_USED_GB" "0.50"; then
    (( USAGE_SCORE += 1 ))
    PROFILE_REASONS+=("Swap in use is ${SWAP_USED_GB} GB, which suggests occasional memory spillover.")
  fi

  if [[ -n "$PROFILE_OVERRIDE" ]]; then
    USAGE_PROFILE="$PROFILE_OVERRIDE"
    PROFILE_SOURCE="manual override"
  else
    if (( USAGE_SCORE >= 6 )); then
      USAGE_PROFILE="heavy"
    elif (( USAGE_SCORE >= 3 )); then
      USAGE_PROFILE="typical"
    else
      USAGE_PROFILE="light"
    fi
    PROFILE_SOURCE="objective signals"
  fi
}

compute_upgrade_pressure() {
  UPGRADE_SCORE=0
  UPGRADE_REASONS=()

  if [[ "$CHIP" == *"Intel"* ]]; then
    (( UPGRADE_SCORE += 30 ))
    UPGRADE_REASONS+=("Intel platform: Apple Silicon generations after 2020 are materially better on efficiency and sustained performance.")
  fi

  if [[ "$CURRENT_MODEL_AGE" != "unknown" ]]; then
    if (( CURRENT_MODEL_AGE >= 6 )); then
      (( UPGRADE_SCORE += 20 ))
      UPGRADE_REASONS+=("Release age is about ${CURRENT_MODEL_AGE} years.")
    elif (( CURRENT_MODEL_AGE >= 4 )); then
      (( UPGRADE_SCORE += 10 ))
      UPGRADE_REASONS+=("Release age is about ${CURRENT_MODEL_AGE} years.")
    fi
  fi

  if float_ge "$CPU_LOAD_RATIO" "1.00"; then
    (( UPGRADE_SCORE += 15 ))
    UPGRADE_REASONS+=("Current load is ${CPU_LOAD_RATIO}x logical cores, which means the machine is frequently saturated.")
  elif float_ge "$CPU_LOAD_RATIO" "0.70"; then
    (( UPGRADE_SCORE += 8 ))
    UPGRADE_REASONS+=("Current load is ${CPU_LOAD_RATIO}x logical cores, which means headroom is limited.")
  fi

  if [[ "$MEMORY_FREE_PCT" != "N/A" ]]; then
    if (( MEMORY_FREE_PCT <= 30 )); then
      (( UPGRADE_SCORE += 15 ))
      UPGRADE_REASONS+=("System-wide memory free percentage is ${MEMORY_FREE_PCT}%.")
    elif (( MEMORY_FREE_PCT <= 55 )); then
      (( UPGRADE_SCORE += 8 ))
      UPGRADE_REASONS+=("System-wide memory free percentage is ${MEMORY_FREE_PCT}%.")
    fi
  fi

  if float_ge "$SWAP_USED_GB" "2.00"; then
    (( UPGRADE_SCORE += 10 ))
    UPGRADE_REASONS+=("Swap in use is ${SWAP_USED_GB} GB.")
  elif float_ge "$SWAP_USED_GB" "0.50"; then
    (( UPGRADE_SCORE += 5 ))
    UPGRADE_REASONS+=("Swap in use is ${SWAP_USED_GB} GB.")
  fi

  if (( DISK_FREE_PCT <= 15 )); then
    (( UPGRADE_SCORE += 10 ))
    UPGRADE_REASONS+=("Only ${DISK_FREE_PCT}% of internal storage is free.")
  elif (( DISK_FREE_PCT <= 25 )); then
    (( UPGRADE_SCORE += 5 ))
    UPGRADE_REASONS+=("Internal storage free space is down to ${DISK_FREE_PCT}%.")
  fi

  if [[ "$BATTERY_CONDITION" != "N/A" && "$BATTERY_CONDITION" != "Normal" ]]; then
    (( UPGRADE_SCORE += 10 ))
    UPGRADE_REASONS+=("Battery condition is reported as ${BATTERY_CONDITION}.")
  fi

  if [[ "$BATTERY_CYCLE_COUNT" == <-> ]]; then
    if (( BATTERY_CYCLE_COUNT >= 800 )); then
      (( UPGRADE_SCORE += 10 ))
      UPGRADE_REASONS+=("Battery cycle count is ${BATTERY_CYCLE_COUNT}.")
    elif (( BATTERY_CYCLE_COUNT >= 500 )); then
      (( UPGRADE_SCORE += 5 ))
      UPGRADE_REASONS+=("Battery cycle count is ${BATTERY_CYCLE_COUNT}.")
    fi
  fi

  (( UPGRADE_SCORE > 100 )) && UPGRADE_SCORE=100

  if (( UPGRADE_SCORE >= 75 )); then
    UPGRADE_STATUS="upgrade soon"
    UPGRADE_ACTION="Replace soon"
  elif (( UPGRADE_SCORE >= 50 )); then
    UPGRADE_STATUS="upgrade-worthy"
    UPGRADE_ACTION="Plan a replacement"
  elif (( UPGRADE_SCORE >= 25 )); then
    UPGRADE_STATUS="monitor"
    UPGRADE_ACTION="Monitor and price a replacement"
  else
    UPGRADE_STATUS="comfortable"
    UPGRADE_ACTION="Keep current MacBook"
  fi
}

build_recommendation() {
  local current_tier=0
  local latest_track_tier=0

  if [[ -n "$CURRENT_GENERATION_KEY" ]]; then
    current_tier="${GEN_TIER[$CURRENT_GENERATION_KEY]}"
  fi
  if [[ -n "$CURRENT_TRACK_LATEST_KEY" ]]; then
    latest_track_tier="${GEN_TIER[$CURRENT_TRACK_LATEST_KEY]}"
  fi

  if (( CURRENT_IS_LATEST == 1 )) && (( UPGRADE_SCORE < 50 )); then
    RECOMMENDATION_HEADLINE="Your MacBook is already on the latest-known generation in this script."
    RECOMMENDATION_MIN="Keep the current machine. If you buy again, target more memory or SSD rather than a newer generation label."
    RECOMMENDATION_BEST="Stay in the same family and increase configuration only when your own pressure metrics justify it."
    RECOMMENDATION_NOTE="The script cannot recommend a newer MacBook generation than the 2026 catalog it ships with."
    return
  fi

  if (( UPGRADE_SCORE < 25 )) && [[ -n "$CURRENT_GENERATION_KEY" ]] && (( current_tier >= 6 )); then
    RECOMMENDATION_HEADLINE="No urgent MacBook purchase is indicated."
    RECOMMENDATION_MIN="Keep the current machine and revisit only if load ratio, memory pressure, or battery health worsens."
    RECOMMENDATION_BEST="If you replace anyway, buy for more memory and storage, not just a small generation bump."
    RECOMMENDATION_NOTE="This recommendation is based on the local snapshot, not on budget or future project plans."
    return
  fi

  case "$USAGE_PROFILE" in
    light)
      RECOMMENDATION_HEADLINE="Favor an Air unless you know you need sustained pro workloads."
      RECOMMENDATION_MIN="Minimum buy: ${GEN_LABEL[air-2025-m4]} with 16 GB memory and 512 GB SSD."
      RECOMMENDATION_BEST="Best fit: ${GEN_LABEL[air-2026-m5]} with 16 GB or 24 GB memory and 512 GB SSD."
      RECOMMENDATION_NOTE="Choose a 15-inch Air only for screen size and battery priorities; the performance class is still Air."
      ;;
    typical)
      if float_ge "$CPU_LOAD_RATIO" "1.00" || { [[ "$MEMORY_FREE_PCT" != "N/A" ]] && (( MEMORY_FREE_PCT <= 40 )); }; then
        RECOMMENDATION_HEADLINE="Your workload is leaning into Pro territory."
        RECOMMENDATION_MIN="Minimum buy: ${GEN_LABEL[pro-2025-14-base-m5]} with 24 GB memory and at least 512 GB SSD."
        RECOMMENDATION_BEST="Best fit: ${GEN_LABEL[pro-2026-14-16-m5-pro-max]} with an M5 Pro chip, 36 GB memory, and 1 TB SSD."
        RECOMMENDATION_NOTE="This is the better fit when compile jobs, containers, or long multitasking sessions are routine."
      else
        RECOMMENDATION_HEADLINE="A well-configured Air is enough unless you need longer sustained bursts."
        RECOMMENDATION_MIN="Minimum buy: ${GEN_LABEL[air-2026-m5]} with 24 GB memory and 512 GB SSD."
        RECOMMENDATION_BEST="Best fit: ${GEN_LABEL[pro-2025-14-base-m5]} with 24 GB or 32 GB memory and 1 TB SSD."
        RECOMMENDATION_NOTE="Air wins on portability and comfort. Step up to Pro if you repeatedly hit memory or load pressure."
      fi
      ;;
    heavy)
      RECOMMENDATION_HEADLINE="A Pro-class MacBook is justified by the current signals."
      RECOMMENDATION_MIN="Minimum buy: ${GEN_LABEL[pro-2026-14-16-m5-pro-max]} with an M5 Pro chip, 36 GB memory, and 1 TB SSD."
      RECOMMENDATION_BEST="Best fit: ${GEN_LABEL[pro-2026-14-16-m5-pro-max]} with an M5 Max chip, 48 GB to 64 GB or more, and 1 TB to 2 TB SSD."
      RECOMMENDATION_NOTE="If you already own a late-generation Pro, the bigger decision is memory and SSD sizing, not just the CPU label."
      ;;
  esac

  if [[ -n "$CURRENT_GENERATION_KEY" && -n "$CURRENT_TRACK_LATEST_KEY" ]] && (( current_tier >= latest_track_tier - 1 )) && (( UPGRADE_SCORE < 50 )); then
    RECOMMENDATION_NOTE="${RECOMMENDATION_NOTE} You are already close to the latest performance tier, so only buy if your own pressure metrics stay high."
  fi
}

compact_chip_label() {
  local chip="$1"
  chip="${chip#Apple }"
  chip="${chip#Intel }"
  chip="${chip/Core /}"
  chip="${chip//  / }"
  echo "$chip"
}

build_followup_timeline() {
  FOLLOWUP_TIMELINE=""
  FOLLOWUP_NOTE=""

  if [[ -z "$CURRENT_GENERATION_KEY" ]]; then
    FOLLOWUP_NOTE="The current MacBook could not be matched cleanly, so the follow-up path is approximate."
    return
  fi

  if [[ "$CURRENT_TRACK_FAMILY" == "MacBook" ]]; then
    if [[ "$USAGE_PROFILE" == "heavy" ]]; then
      FOLLOWUP_TIMELINE="2017 MacBook ended -> 2021 M1 Pro/Max -> 2023 M2 Pro/Max -> 2023 M3 Pro/Max -> 2024 M4 Pro/Max -> 2026 M5 Pro/Max"
      FOLLOWUP_NOTE="The plain 12-inch MacBook line ended in 2017, so the modern heavy-use replacement path is MacBook Pro."
    else
      FOLLOWUP_TIMELINE="2017 MacBook ended -> 2020 M1 Air -> 2022 M2 Air -> 2024 M3 Air -> 2025 M4 Air -> 2026 M5 Air"
      FOLLOWUP_NOTE="The plain 12-inch MacBook line ended in 2017, so the modern light-use replacement path is MacBook Air."
    fi
    return
  fi

  local row key order family year label chip tier best_for notes short_label
  for row in "${GENERATION_ROWS[@]}"; do
    IFS='|' read -r key order family year label chip tier best_for notes <<< "$row"
    if [[ "$family" == "$CURRENT_TRACK_FAMILY" ]] && (( order > GEN_ORDER[$CURRENT_GENERATION_KEY] )); then
      short_label="${year} $(compact_chip_label "$chip")"
      if [[ -z "$FOLLOWUP_TIMELINE" ]]; then
        FOLLOWUP_TIMELINE="$short_label"
      else
        FOLLOWUP_TIMELINE="${FOLLOWUP_TIMELINE} -> ${short_label}"
      fi
    fi
  done

  if [[ -z "$FOLLOWUP_TIMELINE" ]]; then
    FOLLOWUP_TIMELINE="You already have the newest model family in this 2026 script catalog."
  fi

  if [[ "$CURRENT_TRACK_FAMILY" == "MacBook Pro" && "$USAGE_PROFILE" != "heavy" ]]; then
    FOLLOWUP_NOTE="If you care more about portability and quiet operation than sustained peak speed, the Air line is also worth cross-shopping."
  fi
}

build_explainer() {
  WHY_LINES=()
  HOW_LINES=()
  WHAT_NEEDS=""
  WHAT_COULD=""
  STRETCH_IT=""

  case "$UPGRADE_STATUS" in
    "upgrade soon")
      LAYPERSON_SUMMARY="This MacBook is still usable, but it is strained enough that replacing it soon is reasonable."
      ;;
    "upgrade-worthy")
      LAYPERSON_SUMMARY="This MacBook still works, but planning a replacement now makes sense."
      ;;
    "monitor")
      LAYPERSON_SUMMARY="This MacBook is okay for now, but there are a few signs worth watching."
      ;;
    *)
      LAYPERSON_SUMMARY="This MacBook looks healthy enough to keep using. There is no clear urgent reason to replace it."
      ;;
  esac

  if [[ "$CHIP" == *"Intel"* ]]; then
    local release_year="older"
    [[ -n "$CURRENT_GENERATION_KEY" ]] && release_year="${GEN_YEAR[$CURRENT_GENERATION_KEY]}"
    WHY_LINES+=("This is a ${release_year} Intel MacBook. The main gap versus newer MacBooks is that Apple Silicon machines are much faster per watt, so they usually run cooler, quieter, and longer on battery.")
  elif [[ "$CURRENT_MODEL_AGE" != "unknown" ]] && (( CURRENT_MODEL_AGE >= 6 )); then
    WHY_LINES+=("This MacBook is about ${CURRENT_MODEL_AGE} years old, which is enough time for newer generations to feel noticeably better even if the current machine is still functional.")
  fi

  if float_ge "$CPU_LOAD_RATIO" "1.00"; then
    WHY_LINES+=("The processor is currently overloaded. In plain English: more work is waiting than the CPU can finish comfortably.")
  elif float_ge "$CPU_LOAD_RATIO" "0.70"; then
    WHY_LINES+=("The processor is working hard enough that there is not much headroom left for extra tasks.")
  fi

  if float_ge "$SWAP_USED_GB" "2.00" || { [[ "$MEMORY_FREE_PCT" != "N/A" ]] && (( MEMORY_FREE_PCT <= 30 )); }; then
    WHY_LINES+=("Memory is under pressure. In plain English: the Mac has started leaning on storage as backup memory, which usually makes things feel slower.")
  elif float_ge "$SWAP_USED_GB" "0.50" || { [[ "$MEMORY_FREE_PCT" != "N/A" ]] && (( MEMORY_FREE_PCT <= 55 )); }; then
    WHY_LINES+=("Memory headroom is limited, so heavy multitasking could feel sticky sooner than you want.")
  fi

  if (( DISK_FREE_PCT <= 20 )); then
    WHY_LINES+=("Storage is getting tight. Macs are more comfortable when they keep roughly 15% to 20% of the drive free.")
  fi

  if [[ "$BATTERY_CONDITION" != "N/A" && "$BATTERY_CONDITION" != "Normal" ]]; then
    WHY_LINES+=("Battery health is no longer normal, so unplugged use is part of the problem.")
  elif [[ "$BATTERY_CYCLE_COUNT" == <-> ]] && (( BATTERY_CYCLE_COUNT >= 800 )); then
    WHY_LINES+=("Battery wear is becoming significant, which matters if you rely on this Mac away from power.")
  fi

  if (( ${#WHY_LINES[@]} == 0 )); then
    WHY_LINES+=("This snapshot does not show a clear hardware or performance problem.")
  fi

  if (( UPGRADE_SCORE >= 50 )); then
    WHAT_NEEDS="If the slowness or heat you notice matches your normal work, start planning a replacement instead of waiting for a failure."
  elif (( UPGRADE_SCORE >= 25 )); then
    WHAT_NEEDS="Nothing urgent needs to be bought today, but it is worth re-checking the Mac when it feels slow, hot, or noisy."
  else
    WHAT_NEEDS="Nothing urgent needs to be done. Keep using the Mac."
  fi

  if (( DISK_FREE_PCT <= 20 )); then
    STRETCH_IT="${STRETCH_IT}Free storage until around 20% of the drive is open. "
  fi
  if [[ "$BATTERY_CONDITION" != "N/A" && "$BATTERY_CONDITION" != "Normal" ]]; then
    STRETCH_IT="${STRETCH_IT}If you want to keep this Mac longer, battery service is worth considering. "
  elif [[ "$BATTERY_CYCLE_COUNT" == <-> ]] && (( BATTERY_CYCLE_COUNT >= 800 )); then
    STRETCH_IT="${STRETCH_IT}If unplugged time matters, battery service could buy you more comfortable use. "
  fi
  if [[ "$CHIP" == *"Intel"* ]] && (( UPGRADE_SCORE >= 50 )); then
    STRETCH_IT="${STRETCH_IT}Small tune-ups can help, but they will not remove the Intel-to-Apple-Silicon gap. "
  fi
  STRETCH_IT="${STRETCH_IT%" "}"

  case "$USAGE_PROFILE" in
    light)
      WHAT_COULD="If you buy, an Air is the straightforward choice. Aim for an M5 Air with 16 GB to 24 GB memory."
      ;;
    typical)
      if float_ge "$CPU_LOAD_RATIO" "1.00" || { [[ "$MEMORY_FREE_PCT" != "N/A" ]] && (( MEMORY_FREE_PCT <= 40 )); }; then
        WHAT_COULD="If you buy, step up to a Pro. An M5 Pro MacBook Pro with 24 GB to 36 GB memory is the sensible fit."
      else
        WHAT_COULD="If you buy, choose based on comfort: an M5 Air with 24 GB memory for portability, or a base M5 MacBook Pro for more headroom."
      fi
      ;;
    heavy)
      WHAT_COULD="If you buy, go straight to a Pro. Treat an M5 Pro MacBook Pro with 36 GB memory as the floor, and use M5 Max only if you know you need more runway."
      ;;
  esac

  if float_ge "$CPU_LOAD_RATIO" "0.70"; then
    HOW_LINES+=("CPU load is ${CPU_LOAD_RATIO}x. Around 1.0x means the processor is fully busy; above 1.0x means work is waiting in line.")
  fi

  if float_ge "$SWAP_USED_GB" "0.50"; then
    HOW_LINES+=("Swap is ${SWAP_USED_GB} GB. Swap means the Mac is using storage as emergency memory, which is slower than real RAM.")
  elif [[ "$MEMORY_FREE_PCT" != "N/A" ]]; then
    if (( MEMORY_FREE_PCT <= 55 )); then
      HOW_LINES+=("Memory free is ${MEMORY_FREE_PCT}%. Lower values mean less breathing room for multitasking.")
    else
      HOW_LINES+=("Memory free is ${MEMORY_FREE_PCT}%. That is healthy right now.")
    fi
  fi

  HOW_LINES+=("Free storage is ${DISK_FREE_PCT}%. Macs are usually happier when they keep about 15% to 20% free.")

  if [[ "$CHIP" == *"Intel"* ]]; then
    HOW_LINES+=("Intel versus Apple Silicon: newer Apple chips do more work per watt, which usually means less fan noise, less heat, and better battery life.")
  fi
}

verdict_section() {
  section "Verdict"
  echo "$LAYPERSON_SUMMARY"
  echo "Model: ${CURRENT_GENERATION_LABEL}"
  if [[ "$CURRENT_MODEL_AGE" != "unknown" ]]; then
    echo "Age: About ${CURRENT_MODEL_AGE} years since release"
  fi
}

why_section() {
  section "What The Issue Is"
  local line count
  count=0
  for line in "${WHY_LINES[@]}"; do
    echo "- $line"
    (( count++ ))
    (( count >= 3 )) && break
  done
}

actions_section() {
  section "What To Do"
  echo "Needs: $WHAT_NEEDS"
  echo "Could: $WHAT_COULD"
  if [[ -n "$STRETCH_IT" ]]; then
    echo "Stretch it: $STRETCH_IT"
  fi
}

followup_section() {
  section "Follow-Up Path"
  echo "$FOLLOWUP_TIMELINE"
  if [[ -n "$FOLLOWUP_NOTE" ]]; then
    echo "Note: $FOLLOWUP_NOTE"
  fi
}

how_decided_section() {
  section "How I Decided"
  local line
  for line in "${HOW_LINES[@]}"; do
    echo "- $line"
  done
}

technical_section() {
  section "Technical Details"
  echo "Model identifier: ${MODEL_IDENTIFIER:-N/A}"
  echo "Chip / CPU: $CHIP"
  echo "Usage profile: $USAGE_PROFILE (${PROFILE_SOURCE})"
  echo "Upgrade pressure: ${UPGRADE_SCORE}/100 (${UPGRADE_STATUS})"
  echo "Memory: ${RAM_GB} GB"
  echo "CPU cores: ${PHYSICAL_CORES} physical / ${LOGICAL_CORES} logical"
  echo "Load averages: $LOAD_1M / $LOAD_5M / $LOAD_15M"
  echo "Memory free: ${MEMORY_FREE_PCT}%"
  echo "Swap in use: ${SWAP_USED_GB} GB"
  echo "Disk: ${DISK_TOTAL_GB} GB total, ${DISK_FREE_GB} GB free (${DISK_FREE_PCT}%)"
  if [[ "$BATTERY_PRESENT" == "yes" ]]; then
    echo "Battery: ${BATTERY_CHARGE_PCT}% charge, ${BATTERY_CYCLE_COUNT} cycles, condition ${BATTERY_CONDITION}"
  fi
  if (( ${#HEAVY_FOUND[@]} > 0 || ${#TYPICAL_FOUND[@]} > 0 )); then
    echo "Detected apps: ${HEAVY_FOUND[*]} ${TYPICAL_FOUND[*]}"
  fi
}

render_report() {
  header "MacBook Usage Dashboard"
  echo "Version: $VERSION"
  echo "Date:    $TIMESTAMP"
  echo "Catalog: MacBook through 2017, Air through M5 (2026), Pro through M5 Pro / Max (2026)"
  divider

  verdict_section
  why_section
  actions_section
  followup_section
  how_decided_section
  if (( SHOW_TECHNICAL )); then
    technical_section
  fi
}

main() {
  parse_args "$@"
  init_catalog
  collect_system_facts
  detect_tooling_signals
  detect_usage_profile
  resolve_generation_key
  compute_upgrade_pressure
  build_followup_timeline
  build_explainer

  local tmp_output
  tmp_output="$(mktemp /tmp/macbook_usage_dashboard.XXXXXX)"
  trap "rm -f '$tmp_output'" EXIT INT TERM
  mkdir -p "$(dirname "$OUTPUT_FILE")"
  render_report | tee "$tmp_output"
  if sed -E $'s/\x1B\\[[0-9;]*m//g' "$tmp_output" > "$OUTPUT_FILE"; then
    echo ""
    echo "Report saved to $OUTPUT_FILE"
  else
    echo "Failed to write report to $OUTPUT_FILE" >&2
    exit 1
  fi
}

main "$@"
