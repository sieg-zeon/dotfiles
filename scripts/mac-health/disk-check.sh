#!/bin/bash
# 毎日実行する。空き容量が閾値を下回ったときだけ通知する（Claude は使わない）

set -euo pipefail

MIN_FREE_GB="${MAC_HEALTH_MIN_FREE_GB:-20}"

# df -k の 4 列目が空き容量 (KB)
free_kb=$(df -k /System/Volumes/Data | awk 'NR == 2 { print $4 }')
free_gb=$((free_kb / 1024 / 1024))

echo "$(date '+%F %T') free=${free_gb}GB threshold=${MIN_FREE_GB}GB"

if [ "$free_gb" -lt "$MIN_FREE_GB" ]; then
    osascript -e "display notification \"空き容量が ${free_gb}GB です（閾値 ${MIN_FREE_GB}GB）\" with title \"Mac 健康診断\" subtitle \"ディスク残量が少なくなっています\" sound name \"Basso\""
fi
