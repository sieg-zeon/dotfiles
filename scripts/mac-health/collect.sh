#!/bin/bash
# Mac の状態を読み取り専用コマンドだけで集めて標準出力に書く
# weekly-report.sh がこの出力を Claude に渡す。ファイルや設定は変更しない

set -uo pipefail

section() {
    printf '\n## %s\n' "$1"
}

# 存在するディレクトリだけ容量を測る（権限で読めない分は無視する）
measure() {
    local dir
    for dir in "$@"; do
        if [ -d "$dir" ]; then
            du -sh "$dir" 2>/dev/null
        fi
    done
}

# 配下の内訳も知りたい大きなフォルダ用。合計と直下の上位 5 件を 1 回の走査で出す
measure_breakdown() {
    local dir
    for dir in "$@"; do
        if [ -d "$dir" ]; then
            du -d 1 -h "$dir" 2>/dev/null | sort -hr | head -n 6
        fi
    done
}

section "ディスク空き容量 (df -h)"
df -h /System/Volumes/Data

section "スワップ (sysctl vm.swapusage)"
sysctl vm.swapusage

section "メモリ圧迫度 (memory_pressure)"
memory_pressure 2>/dev/null | tail -n 1

section "開発キャッシュの容量 (du -sh)"
measure \
    "$HOME/Library/Developer/Xcode/DerivedData" \
    "$HOME/Library/Developer/Xcode/Archives" \
    "$HOME/Library/Developer/Xcode/iOS DeviceSupport" \
    "$HOME/Library/Developer/CoreSimulator" \
    "$HOME/Library/pnpm" \
    "$HOME/.npm" \
    "$HOME/.local/share/mise" \
    "$HOME/Library/Containers/com.docker.docker"

section "キャッシュフォルダの合計と直下の上位 5 件 (du -d 1 -h)"
measure_breakdown \
    "$HOME/Library/Caches" \
    "$HOME/.cache"

section "AI ツール関連フォルダの容量 (du -sh)"
measure \
    "$HOME/.claude" \
    "$HOME/.claude/projects" \
    "$HOME/.codex" \
    "$HOME/.gemini" \
    "$HOME/.cursor" \
    "$HOME/Library/Application Support/Claude"

section "Time Machine のローカルスナップショット (tmutil listlocalsnapshots /)"
tmutil listlocalsnapshots / 2>&1

section "メモリ使用量の多いプロセス上位 15 件 (RSS MB / PID / コマンド)"
# 引数には秘密情報が入りうるので、コマンド名だけを出す
ps -axo rss=,pid=,comm= -m | head -n 15 |
    awk '{ rss = $1; pid = $2; $1 = ""; $2 = ""; sub(/^ +/, ""); printf "%7.0f MB  %6s  %s\n", rss / 1024, pid, $0 }'

section "起動中の iOS シミュレータ (xcrun simctl list devices booted)"
if xcrun --find simctl >/dev/null 2>&1; then
    xcrun simctl list devices booted
else
    echo "simctl なし（Xcode 未導入）"
fi

section "iCloud 同期フォルダ配下の git リポジトリ"
ICLOUD_DIR="$HOME/Library/Mobile Documents/com~apple~CloudDocs"
if [ -d "$ICLOUD_DIR/Desktop" ] || [ -d "$ICLOUD_DIR/Documents" ]; then
    echo "「デスクトップ」と「書類」の iCloud 同期: 有効"
else
    echo "「デスクトップ」と「書類」の iCloud 同期: 無効"
fi
repos=$(find "$ICLOUD_DIR" "$HOME/Desktop" "$HOME/Documents" -maxdepth 4 -type d -name .git 2>/dev/null | head -n 20)
if [ -n "$repos" ]; then
    echo "$repos"
else
    echo "見つからなかった（深さ 4 まで。権限で読めないフォルダは対象外）"
fi

section "Claude Code の cleanupPeriodDays (~/.claude/settings.json)"
grep -E '"cleanupPeriodDays"' "$HOME/.claude/settings.json" 2>/dev/null || echo "未設定（既定値）"
