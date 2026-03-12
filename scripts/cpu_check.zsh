#!/bin/bash
echo "=== CPU Limits ==="
pmset -g therm | grep -E 'CPU_Speed_Limit|CPU_Scheduler_Limit'
echo
echo "=== Sleep Blockers ==="
pmset -g assertions | grep -B1 "Prevent"
echo
echo "=== Top CPU ==="
ps -A -o %cpu,command | sort -nr | head -n 5
echo
echo "=== Power Source ==="
pmset -g batt | grep -E "Now drawing from"

