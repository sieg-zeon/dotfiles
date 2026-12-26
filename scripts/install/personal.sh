#!/bin/bash
# 個人の Mac だけで実行する設定。勤務先の PC では実行しない
# setup.sh からは呼ばない。公開リポジトリなので、個人の情報は書かず非公開リポジトリへのリンクだけを張る

set -euo pipefail

# Load common functions
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

# Initialize directories
get_directories

echo "--- Personal Setup ---"

# aws-manage: 個人の AWS アカウントを管理する CDK
AWS_MANAGE_DIR="$HOME/projects/aws-manage"
if [ ! -d "$AWS_MANAGE_DIR" ]; then
    echo "Cloning aws-manage..."
    ensure_directory "$HOME/projects"
    if ! gh repo clone sieg-zeon/aws-manage "$AWS_MANAGE_DIR"; then
        echo "  ❌ clone に失敗しました。gh auth login を済ませてから、もう一度実行してください"
        exit 1
    fi
fi

# Claude Code の全プロジェクト共通ルール（~/.claude/rules 配下は起動時に読み込まれる）
RULE_FILE="$AWS_MANAGE_DIR/claude/aws-manage.md"
if [ ! -f "$RULE_FILE" ]; then
    echo "  ❌ $RULE_FILE がありません。aws-manage を最新にしてから、もう一度実行してください"
    exit 1
fi
ensure_directory "$HOME/.claude/rules"
create_symlink "$RULE_FILE" "$HOME/.claude/rules/aws-manage.md" "Claude Code rule: aws-manage"

echo "✓ Personal setup completed"
