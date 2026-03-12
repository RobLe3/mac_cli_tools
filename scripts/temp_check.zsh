#!/bin/zsh

# ─────────────────────────────────────────────────────
# Thermal Logger Script for macOS
# Logs CPU temperature, fan speed, and thermal state
# Default: runs for 5 minutes, logs every 30 seconds
# Summary includes interpretation & warning detection
# ─────────────────────────────────────────────────────

# === CONFIGURATION PARAMETERS ===
LOGFILE=~/thermal_log.txt
INTERVAL=30       # seconds between samples
DURATION=300      # total duration in seconds (default: 5 minutes)
TMPFILE=$(mktemp /tmp/thermal_raw.XXXXXX)

# === START LOGGING ===
echo "==== Thermal Logging Started: $(date) ====" | tee -a "$LOGFILE"
echo "Interval: ${INTERVAL}s | Duration: ${DURATION}s" | tee -a "$LOGFILE"
echo "" | tee -a "$LOGFILE"

end=$((SECONDS + DURATION))

while [ $SECONDS -lt $end ]; do
  {
    echo "=== [$(date '+%Y-%m-%d %H:%M:%S')] ==="
    istats cpu temp
    istats fan speed
    pmset -g therm
    echo ""
  } | tee -a "$LOGFILE" | tee -a "$TMPFILE"
  sleep $INTERVAL
done

echo "==== Logging Ended: $(date) ====" | tee -a "$LOGFILE"
echo "" | tee -a "$LOGFILE"

# === ANALYSIS ===
cpu_temps=($(grep 'CPU temp' "$TMPFILE" | awk '{print $3}' | tr -d '°C'))
fan_speeds=($(grep 'Fan [01] speed' "$TMPFILE" | awk '{print $4}'))

# Compute average CPU temp
sum=0
for t in $cpu_temps; do (( sum += ${t%.*} )); done
avg_temp=$(( sum / ${#cpu_temps} ))

# Compute max fan speed
max_fan=0
for f in $fan_speeds; do
  f=${f%.*}
  (( f > max_fan )) && max_fan=$f
done

# Check for throttling or thermal warnings
throttle_flags=$(grep -Ei 'CPU_Speed_Limit|Thermal warning' "$TMPFILE" | grep -v '= 100')

# === SUMMARY ===
echo "==== Thermal Summary (Generated: $(date)) ====" | tee -a "$LOGFILE"
echo "Average CPU Temperature : ${avg_temp}°C" | tee -a "$LOGFILE"
echo "Maximum Fan Speed       : ${max_fan} RPM" | tee -a "$LOGFILE"

# === INTERPRETATION ===
echo "" | tee -a "$LOGFILE"
echo "==== Diagnostic Rationale ====" | tee -a "$LOGFILE"

if (( avg_temp >= 80 )); then
  echo "⚠️  High average CPU temperature — cooling is working hard, risk of throttling likely." | tee -a "$LOGFILE"
elif (( avg_temp >= 70 )); then
  echo "🟡 Moderately high CPU temp — expected during load, but watch sustained behavior." | tee -a "$LOGFILE"
else
  echo "🟢 CPU temperature within safe range." | tee -a "$LOGFILE"
fi

if (( max_fan >= 6000 )); then
  echo "⚠️  Fan reached emergency RPM levels — device was thermally saturated." | tee -a "$LOGFILE"
elif (( max_fan >= 4500 )); then
  echo "🟡 Fan was moderately high — cooling system active, but under control." | tee -a "$LOGFILE"
else
  echo "🟢 Fan speed remained low — system stayed cool." | tee -a "$LOGFILE"
fi

if [[ -n "$throttle_flags" ]]; then
  echo "⚠️  Throttling detected:" | tee -a "$LOGFILE"
  echo "$throttle_flags" | tee -a "$LOGFILE"
else
  echo "✅ No throttling or thermal performance limits observed." | tee -a "$LOGFILE"
fi

# Cleanup
rm "$TMPFILE"

