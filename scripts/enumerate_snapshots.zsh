#!/bin/zsh

set -e

echo "==== Systeminfo ===="
date
sw_vers
echo
echo "Hostname: $(scutil --get LocalHostName)"
echo

echo "==== APFS Struktur (internes Laufwerk) ===="
diskutil list
echo
diskutil apfs list
echo

echo "==== Lokale Time Machine Snapshots auf / ===="
locals=$(tmutil listlocalsnapshots / | grep com.apple.TimeMachine || true)
if [[ -z "$locals" ]]; then
  echo "Keine lokalen Snapshots gefunden"
else
  echo "$locals"
  local_count=$(echo "$locals" | wc -l | tr -d ' ')
  echo
  echo "Anzahl lokaler Snapshots: $local_count"
  echo

  echo "Näherungsweise Größen lokaler Snapshots (du -sh):"
  comp_name=$(scutil --get ComputerName)
  base="/Volumes/com.apple.TimeMachine.localsnapshots/Backups.backupdb/$comp_name"

  while IFS= read -r line; do
    ts=${line##*.TimeMachine.}
    ts=${ts%.local}
    snap_path="$base/$ts"

    if [[ -d "$snap_path" ]]; then
      size=$(sudo du -sh "$snap_path" 2>/dev/null | awk '{print $1}')
      printf "%-8s  %s\n" "$size" "$ts"
    else
      echo "[kein Verzeichnis gefunden für $ts unter $snap_path]"
    fi
  done <<< "$locals"
  echo
fi

echo "==== APFS System Snapshot (OS Update) ===="
diskutil apfs listSnapshots / | sed 's/^/    /'
echo

echo "==== Externes Time Machine Volume ===="
if mount | grep -q "/Volumes/TimeMachine "; then
  echo "Time Machine Volume erkannt."
  df -h /Volumes/TimeMachine
  echo

  echo "Backups laut tmutil listbackups:"
  backups=$(sudo tmutil listbackups)
  echo "$backups"
  backup_count=$(echo "$backups" | wc -l | tr -d ' ')
  echo
  echo "Anzahl Backups auf externem Volume: $backup_count"
  echo "Ältestes Backup: $(echo "$backups" | head -n1)"
  echo "Neuestes Backup: $(echo "$backups" | tail -n1)"
  echo

  echo "Größen je Backup (du -sh, kann dauern):"
  echo
  while IFS= read -r backup; do
    size=$(sudo du -sh "$backup" 2>/dev/null | awk '{print $1}')
    printf "%-8s  %s\n" "$size" "$backup"
  done <<< "$backups"
  echo
else
  echo "Time Machine Volume ist nicht gemountet."
fi

echo "==== Zusammenfassung (kurz) ===="
echo "• Lokale Snapshots auf /:   ${local_count:-0}"
echo "• Externe TM Backups:       ${backup_count:-0}"

