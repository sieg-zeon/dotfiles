#!/bin/bash
# Mac 健康診断の launchd エージェントを登録する（何度実行してもよい）
#   - 毎日 12:00: 空き容量の閾値チェック (disk-check.sh)
#   - 毎週月曜 10:00: Claude による診断レポート (weekly-report.sh)
# 解除するときは uninstall を引数に付ける

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AGENTS_DIR="$HOME/Library/LaunchAgents"
LOG_DIR="$HOME/.local/state/mac-health/logs"
DOMAIN="gui/$(id -u)"
DAILY_LABEL="dotfiles.mac-health.disk-check"
WEEKLY_LABEL="dotfiles.mac-health.weekly-report"

unload_agent() {
    local label="$1"
    launchctl bootout "$DOMAIN/$label" 2>/dev/null || true
}

# write_plist <label> <script> <StartCalendarInterval の中身>
write_plist() {
    local label="$1"
    local script="$2"
    local schedule="$3"

    cat >"$AGENTS_DIR/$label.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>$label</string>
    <key>ProgramArguments</key>
    <array>
        <string>/bin/bash</string>
        <string>$SCRIPT_DIR/$script</string>
    </array>
    <key>EnvironmentVariables</key>
    <dict>
        <key>PATH</key>
        <string>$HOME/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin</string>
    </dict>
    <key>StartCalendarInterval</key>
    <dict>
$schedule
    </dict>
    <key>StandardOutPath</key>
    <string>$LOG_DIR/$label.log</string>
    <key>StandardErrorPath</key>
    <string>$LOG_DIR/$label.log</string>
</dict>
</plist>
EOF
}

load_agent() {
    local label="$1"
    unload_agent "$label"
    launchctl bootstrap "$DOMAIN" "$AGENTS_DIR/$label.plist"
    echo "  ✅ Loaded: $label"
}

if [ "${1:-}" = "uninstall" ]; then
    for label in "$DAILY_LABEL" "$WEEKLY_LABEL"; do
        unload_agent "$label"
        rm -f "$AGENTS_DIR/$label.plist"
        echo "  ✅ Removed: $label"
    done
    exit 0
fi

mkdir -p "$AGENTS_DIR" "$LOG_DIR"

write_plist "$DAILY_LABEL" "disk-check.sh" \
    "        <key>Hour</key><integer>12</integer>
        <key>Minute</key><integer>0</integer>"

# Weekday 1 = 月曜
write_plist "$WEEKLY_LABEL" "weekly-report.sh" \
    "        <key>Weekday</key><integer>1</integer>
        <key>Hour</key><integer>10</integer>
        <key>Minute</key><integer>0</integer>"

load_agent "$DAILY_LABEL"
load_agent "$WEEKLY_LABEL"
