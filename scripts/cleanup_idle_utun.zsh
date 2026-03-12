#!/usr/bin/env zsh
#
# cleanup_idle_utun.zsh  v1.4.1
#
# Safely cleans and removes idle or orphaned virtual network interfaces
# and their Network Services on macOS.
#
# Usage,
#   sudo zsh cleanup_idle_utun.zsh [--dry-run] [--force] [--aggressive] [--nuke-utun] [--busy-threshold BYTES]
#   sudo zsh cleanup_idle_utun.zsh --version
#

set -e
set -u
set -o pipefail
PATH=/usr/sbin:/sbin:/usr/bin:/bin

VERSION="1.4.1"

[[ -n "${ZSH_VERSION:-}" ]] || { echo "Error, must run with zsh" >&2; exit 1; }
[[ $EUID -eq 0 ]] || { echo "Error, must be run with sudo or root" >&2; exit 1; }

for c in ifconfig networksetup scutil launchctl awk sed grep cut sort uniq defaults netstat mktemp; do
  command -v "$c" >/dev/null || { echo "Error, '$c' not found" >&2; exit 1; }
done

# Colors, safe under sudo
autoload -Uz colors 2>/dev/null || true
if whence colors >/dev/null 2>&1; then
  colors
  RED=$fg[red]; GREEN=$fg[green]; BLUE=$fg[blue]; YELLOW=$fg[yellow]; RESET=$reset_color
else
  RED=""; GREEN=""; BLUE=""; YELLOW=""; RESET=""
fi

# Flags
dry_run=false
force=false
aggressive=false
nuke_utun=false
busy_threshold=2048   # bytes per second combined, in plus out

# Args
while [[ $# -gt 0 ]]; do
  case "$1" in
    --version) echo "$VERSION"; exit 0 ;;
    --dry-run) dry_run=true; print -r -- "${YELLOW}dry run${RESET}" ;;
    --force) force=true; print -r -- "${YELLOW}force enabled${RESET}" ;;
    --aggressive) aggressive=true; print -r -- "${YELLOW}aggressive enX handling${RESET}" ;;
    --nuke-utun) nuke_utun=true; print -r -- "${YELLOW}will stop VPN agents for utun cleanup${RESET}" ;;
    --busy-threshold)
      shift
      [[ $# -gt 0 ]] || { echo "Error, --busy-threshold requires number" >&2; exit 1; }
      [[ "$1" == <-> ]] || { echo "Error, busy threshold must be integer" >&2; exit 1; }
      busy_threshold="$1"
      print -r -- "${YELLOW}busy threshold, ${busy_threshold} B per second${RESET}"
      ;;
    *) echo "Unknown option, $1" >&2; exit 1 ;;
  esac
  shift
done

# Log
log_file="/var/log/network_cleanup_$(date +%Y%m%d_%H%M%S).log"
log(){ echo "$1"; print -r -- "$(date '+%F %T'), $1" >> "$log_file"; }

# Essentials
typeset -a essential=( lo0 en0 awdl0 llw0 )
is_essential(){ local i="$1"; (( ${essential[(I)$i]} )); }
is_up(){ ifconfig "$1" 2>/dev/null | grep -q 'flags=.*UP'; }
has_ip(){ ifconfig "$1" 2>/dev/null | grep -qE '^\s*inet6?\s'; }
is_en(){ [[ "$1" == en[0-9]* ]]; }

# Destroy policy, bridges only, utun down only by design
can_destroy(){ [[ "$1" == bridge[0-9]* ]]; }

# Traffic snapshot, BSD netstat
bytes_snapshot(){
  local i="$1"
  netstat -bI "$i" 2>/dev/null | awk '
    NR==1{
      for (j=1;j<=NF;j++){ if ($j=="Ibytes") ib=j; if ($j=="Obytes") ob=j }
      next
    }
    { if (ib && ob){ inb+=$ib; outb+=$ob } }
    END{ if (ib && ob) printf("%s %s\n", inb+0, outb+0) }'
}

is_busy(){
  local i="$1" t="${2:-1}"
  local s1 s2 in1 out1 in2 out2 din dout delta
  s1="$(bytes_snapshot "$i" || true)"; sleep "$t"; s2="$(bytes_snapshot "$i" || true)"
  [[ -z "${s1:-}" || -z "${s2:-}" ]] && { log "    ${YELLOW}traffic check unavailable for $i${RESET}"; return 1; }
  in1="${s1%% *}"; out1="${s1##* }"; in2="${s2%% *}"; out2="${s2##* }"
  din=$(( in2 > in1 ? in2 - in1 : 0 )); dout=$(( out2 > out1 ? out2 - out1 : 0 )); delta=$(( din + dout ))
  if (( delta >= busy_threshold )); then log "    ${BLUE}$i busy, ${delta} B in ${t}s${RESET}"; return 0; else log "    ${BLUE}$i idle traffic, ${delta} B in ${t}s${RESET}"; return 1; fi
}

bring_down(){
  local i="$1"
  [[ "$dry_run" == true ]] && { log "    ${YELLOW}[DRY] ifconfig $i down${RESET}"; return; }
  if ifconfig "$i" down >/dev/null 2>&1; then log "    ${GREEN}✓ $i down${RESET}"; else log "    ${RED}✗ failed to bring $i down${RESET}"; fi
}

destroy_if(){
  local i="$1"
  can_destroy "$i" || return
  [[ "$dry_run" == true ]] && { log "    ${YELLOW}[DRY] ifconfig $i destroy${RESET}"; return; }
  if ifconfig "$i" destroy >/dev/null 2>&1; then log "    ${GREEN}✓ destroyed $i${RESET}"; else log "    ${YELLOW}⚠ could not destroy $i${RESET}"; fi
}

remove_service(){
  local s="$1"
  [[ -z "$s" ]] && return
  [[ "$dry_run" == true ]] && { log "    ${YELLOW}[DRY] remove service \"$s\"${RESET}"; return; }
  if networksetup -removenetworkservice "$s" >/dev/null 2>&1; then log "    ${GREEN}✓ removed \"$s\"${RESET}"; else log "    ${YELLOW}could not remove \"$s\"${RESET}"; fi
}

stop_vpns(){
  if scutil --nc list >/dev/null 2>&1; then
    local names
    names=("${(@f)$(scutil --nc list | awk '/\(Connected\)|\(Verbunden\)/{
      line=$0; sub(/^\* /,"",line); split(line,a,"  "); svc=a[1]; sub(/[[:space:]]+\(.*/,"",svc); print svc }')}")
    for name in "${names[@]}"; do
      [[ -z "$name" ]] && continue
      if [[ "$dry_run" == true ]]; then log "  ${YELLOW}[DRY] stop VPN \"$name\"${RESET}"; else log "  stopping VPN \"$name\""; scutil --nc stop "$name" >/dev/null 2>&1 || true; fi
    done
    (( ${#names} )) && sleep 1
  fi
}

nuke_agents(){
  local ids=( "com.wireguard.macos" "com.wireguard.macos.gui" "com.tailscale.tailscaled" "com.zerotier.one" "com.cloudflare.1dot1dot1dot1.macos" )
  for id in "${ids[@]}"; do
    if launchctl list | grep -q "$id"; then
      if [[ "$dry_run" == true ]]; then log "  ${YELLOW}[DRY] launchctl remove $id${RESET}"; else log "  stopping $id"; launchctl stop "$id" >/dev/null 2>&1 || true; launchctl remove "$id" >/dev/null 2>&1 || true; fi
    fi
  done
}

# Build service to device map, BSD awk only, no submatch
typeset -A svc2if if2svc
tmp_svc_map="$(mktemp -t svcmap.XXXXXX)"
LC_ALL=C networksetup -listnetworkserviceorder 2>/dev/null | awk '
  function trim(s){ gsub(/^[[:space:]]+|[[:space:]]+$/,"",s); return s }
  BEGIN{svc=""}
  /^\([0-9]+\)[[:space:]]/{
    raw=$0
    sub(/^\([0-9]+\)[[:space:]]+/,"",raw)
    sub(/^\*[[:space:]]+/,"",raw)
    idx=index(raw,"(")
    if(idx>0){ name=trim(substr(raw,1,idx-1)); } else { name=trim(raw); }
    if (substr(name,1,1)=="\"" && substr(name,length(name),1)=="\"") name=substr(name,2,length(name)-2)
    svc=name
    next
  }
  /\(Hardware/{
    line=$0
    lastc=0
    for(i=1;i<=length(line);i++) if(substr(line,i,1)==":") lastc=i
    if(lastc>0){
      dev=trim(substr(line,lastc+1))
      sub(/\).*/,"",dev)
      dev=trim(dev)
      if(svc!="" && dev!="") printf("%s\t%s\n",svc,dev)
    }
    svc=""
  }' > "$tmp_svc_map"

# Read and validate devices, avoid zsh glob pitfalls, use grep -Eq
while IFS=$'\t' read -r SVC DEV; do
  [[ -z "$SVC" || -z "$DEV" ]] && continue
  if print -r -- "$DEV" | grep -Eq '^(en[0-9]+|utun[0-9]+|bridge[0-9]+|gif[0-9]+|stf[0-9]+|awdl0|llw0|lo0)$'; then
    svc2if["$SVC"]="$DEV"
    if2svc["$DEV"]="$SVC"
  fi
done < "$tmp_svc_map"
rm -f "$tmp_svc_map"

# Targets
regex='^(utun[0-9]+|gif[0-9]+|stf[0-9]+|bridge[0-9]+|en[1-9][0-9]*)$'
targets=( ${(f)"$(ifconfig -l | tr ' ' '\n' | grep -E "$regex" | sort -V)"} )
(( ${#targets} )) || { log "no targets"; exit 0; }
log "Targets, ${targets[*]}"

if (( ${#svc2if} )); then
  log "Service map,"
  for k v in "${(kv)svc2if}"; do log "  • $k → $v"; done
else
  log "No mapped services found, proceeding on interfaces only."
fi

# Disconnect VPNs, optional agent stop, second pass
stop_vpns
[[ "$nuke_utun" == true ]] && { nuke_agents; sleep 1; stop_vpns; }

# Orphan services
for s d in "${(kv)svc2if}"; do
  if ! ifconfig "$d" >/dev/null 2>&1; then
    log "orphan service \"$s\" → $d"
    remove_service "$s"
  fi
done

# Bound interfaces
for s d in "${(kv)svc2if}"; do
  if ! ifconfig "$d" >/dev/null 2>&1; then continue; fi
  is_essential "$d" && { log "skip essential $d"; continue; }
  if is_en "$d" && [[ "$d" != "en0" ]] && [[ "$aggressive" == false ]]; then
    log "skip $d without --aggressive"; continue
  fi
  if is_up "$d" || has_ip "$d"; then
    if is_busy "$d" 1; then log "keep $d, traffic busy"; continue; fi
  fi
  log "idle $d bound to \"$s\""
  bring_down "$d"
  remove_service "$s"
  destroy_if "$d" || true
done

# Unbound interfaces
remain=( ${(f)"$(ifconfig -l | tr ' ' '\n' | grep -E "$regex" | sort -V)"} )
log "Unbound, ${remain[*]}"
for i in "${remain[@]}"; do
  [[ -n "${if2svc[$i]:-}" ]] && continue
  is_essential "$i" && { log "skip essential $i"; continue; }
  if is_en "$i" && [[ "$i" != "en0" ]] && [[ "$aggressive" == false ]]; then
    log "skip $i without --aggressive"; continue
  fi
  if is_up "$i" || has_ip "$i"; then
    if is_busy "$i" 1; then log "skip $i, traffic busy"; continue; fi
  fi
  log "idle $i"
  bring_down "$i"
  destroy_if "$i" || true
done

# Bridge cleanup
if ifconfig bridge0 >/dev/null 2>&1; then
  members=( ${(f)"$(ifconfig bridge0 2>/dev/null | awk '/member:/{print $2}')" } )
  sharing_on=false
  if defaults read /Library/Preferences/SystemConfiguration/com.apple.nat NAT 2>/dev/null | grep -q "Enabled = 1"; then sharing_on=true; fi
  if (( ${#members[@]} == 0 )) && [[ "$sharing_on" == false ]]; then
    if is_busy bridge0 1; then log "bridge0 busy, keep"; else log "bridge0 empty, destroying"; destroy_if bridge0 || true; fi
  else
    log "bridge0 kept, members or sharing on"
  fi
fi

# Verification
post=( ${(f)"$(ifconfig -l | tr ' ' '\n' | grep -E "$regex" | sort -V)"} )
log "Verification,"
for i in "${post[@]}"; do if is_up "$i"; then log "  • $i UP"; else log "  • $i down"; fi; done

if [[ "$force" == true && "$dry_run" == false ]]; then
  up_left=()
  for i in "${post[@]}"; do is_essential "$i" && continue; is_up "$i" && up_left+=("$i"); done
  if (( ${#up_left} )); then
    log "force restart configd for, ${up_left[*]}"
    launchctl unload -w /System/Library/LaunchDaemons/com.apple.configd.plist >/dev/null 2>&1 || true
    launchctl load   -w /System/Library/LaunchDaemons/com.apple.configd.plist >/dev/null 2>&1 || true
  else
    log "no virtuals remain up, no restart needed"
  fi
fi

log "${GREEN}Cleanup complete${RESET}"
log "Log file, $log_file"
exit 0

