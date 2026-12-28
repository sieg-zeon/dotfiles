#!/bin/bash
# 週 1 回実行する。collect.sh の計測結果を Claude に渡し、診断レポートを保存する
# Claude にはツールを一切渡さない（計測はすべて collect.sh が行う）

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPORT_DIR="${MAC_HEALTH_REPORT_DIR:-$HOME/.local/state/mac-health/reports}"
REPORT_FILE="$REPORT_DIR/$(date +%F).md"

notify() {
    osascript -e "display notification \"$1\" with title \"Mac 健康診断\" sound name \"Glass\""
}

mkdir -p "$REPORT_DIR"
# プロジェクトの CLAUDE.md や設定を読み込まないよう、レポート置き場で実行する
cd "$REPORT_DIR"

if ! bash "$SCRIPT_DIR/collect.sh" |
    claude -p "$(cat "$SCRIPT_DIR/prompt.md")" \
        --tools "" \
        --strict-mcp-config \
        --disable-slash-commands \
        --no-session-persistence \
        --settings '{"disableAllHooks": true}' \
        >"$REPORT_FILE.tmp"; then
    rm -f "$REPORT_FILE.tmp"
    notify "レポートの作成に失敗しました。ログを確認してください"
    exit 1
fi

mv "$REPORT_FILE.tmp" "$REPORT_FILE"
echo "$(date '+%F %T') saved $REPORT_FILE"
notify "レポートを保存しました: $REPORT_FILE"
