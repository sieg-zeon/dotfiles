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

# 個人の有料 API キーを使う Agent Skills（汎用の内容だけを dotfiles に置く）
link_agent_skill "gemini-image-batch" "$DOTFILES_DIR/common/skills/gemini-image-batch"

# AWS MCP Server（個人の AWS アカウントを Claude Code から操作する）
# プロファイル名は個人の情報なので、ここには書かず aws-manage の設定ファイルから読む
# - AWS_MCP_PROFILE: AWS CLI のプロファイル名
# - AWS_MCP_REGION: エンドポイントと操作対象のリージョン
AWS_MCP_ENV_FILE="$AWS_MANAGE_DIR/claude/aws-mcp.env"
if [ ! -f "$AWS_MCP_ENV_FILE" ]; then
    echo "  ❌ $AWS_MCP_ENV_FILE がありません。aws-manage を最新にしてから、もう一度実行してください"
    exit 1
fi
# shellcheck source=/dev/null
source "$AWS_MCP_ENV_FILE"
if command -v claude &> /dev/null; then
    # mcp-proxy-for-aws-cli は依存関係を検証済みのバージョンに固定した CLI 用の配布物
    claude mcp add aws-mcp -s user -- uvx mcp-proxy-for-aws-cli@latest \
        "https://aws-mcp.${AWS_MCP_REGION}.api.aws/mcp" \
        --profile "$AWS_MCP_PROFILE" \
        --metadata "AWS_REGION=${AWS_MCP_REGION}" 2>/dev/null || true
    echo "  ✅ AWS MCP registered"
else
    echo "  ⚠️  claude command not found, skipping AWS MCP setup"
fi

echo "✓ Personal setup completed"
