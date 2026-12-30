#!/bin/bash
# AI tools installation and configuration update script
# This script combines the functionality of the former update-ai-configs.sh

set -euo pipefail

# Load common functions
source "$(dirname "${BASH_SOURCE[0]}")/common.sh"

# Initialize directories
get_directories

echo "--- AI Tools Setup ---"

# Install AI CLI tools
echo "Installing AI CLI tools..."

# Claude Code (native installer)
if command -v claude &> /dev/null; then
    echo "Updating Claude Code..."
    claude update 2>/dev/null && echo "  ✅ Claude Code updated" || echo "  ⚠️  Claude Code update failed"
else
    echo "Installing Claude Code (native installer)..."
    curl -fsSL https://claude.ai/install.sh | bash && echo "  ✅ Claude Code installed" || echo "  ⚠️  Claude Code installation failed"
fi

# ccmanager
install_npm_package "ccmanager" "ccmanager" "ccmanager"

# AI tools configuration
echo "Setting up AI tools configuration..."
setup_ai_tool "claude"

# Claude Code MCP servers (global)
# 環境変数はシェルから継承されるため、envに直接値を保存しない
echo "Setting up Claude Code MCP servers..."
if command -v claude &> /dev/null; then
    claude mcp add playwright -s user -- npx @playwright/mcp@latest 2>/dev/null || true
    claude mcp add chrome-devtools npx chrome-devtools-mcp@latest 2>/dev/null || true
    claude mcp add context7 -s user -- pnpx @upstash/context7-mcp@4.4.4 2>/dev/null || true
    claude mcp add youtube -s user -- npx @anaisbetts/mcp-youtube 2>/dev/null || true
    # github MCPは環境変数が必要（~/.zshrc.localで設定）
    # - GITHUB_PERSONAL_ACCESS_TOKEN: アクセストークン
    # - GITHUB_OWNER: デフォルトのリポジトリオーナー名
    if [ -n "${GITHUB_PERSONAL_ACCESS_TOKEN:-}" ]; then
        claude mcp add github -s user -e GITHUB_PERSONAL_ACCESS_TOKEN="$GITHUB_PERSONAL_ACCESS_TOKEN" -e GITHUB_OWNER="${GITHUB_OWNER:-}" -- npx -y @modelcontextprotocol/server-github 2>/dev/null || true
    else
        echo "  ⚠️  GITHUB_PERSONAL_ACCESS_TOKEN not set, skipping GitHub MCP setup"
    fi
    # GA4 / Search Console MCP（サービスアカウントの鍵がある PC だけに登録する）
    # 鍵は dotfiles に入れない。gcloud の ADC は他の用途と共有しているため使わない
    GOOGLE_MCP_CREDENTIALS="$HOME/.config/google-mcp/service-account.json"
    if [ -f "$GOOGLE_MCP_CREDENTIALS" ]; then
        claude mcp add analytics -s user -e GOOGLE_APPLICATION_CREDENTIALS="$GOOGLE_MCP_CREDENTIALS" -- uvx analytics-mcp@1.1.1 2>/dev/null || true
        # Search Console は公式の MCP がないため、コミュニティ製（AminForou/mcp-gsc）を使う
        claude mcp add search-console -s user -e GSC_CREDENTIALS_PATH="$GOOGLE_MCP_CREDENTIALS" -e GSC_SKIP_OAUTH=true -- uvx mcp-search-console@0.6.0 2>/dev/null || true
        echo "  ✅ Google Analytics / Search Console MCP registered"
    else
        echo "  ⚠️  $GOOGLE_MCP_CREDENTIALS not found, skipping Google Analytics / Search Console MCP setup"
    fi
    # Notion MCP (OAuth認証が必要、Claude Code内で /mcp から認証)
    claude mcp add Notion -s user -t http https://mcp.notion.com/mcp 2>/dev/null || true
    echo "✅ MCP servers registered (playwright, context7, youtube, github, Notion)"
    echo "   ※ Notion MCPは /mcp コマンドで認証が必要です"
else
    echo "⚠️  Claude Code not installed, skipping MCP setup"
fi

# Agent Skills（~/.claude/skills に入る。gh 2.90.0 以上が必要）
echo "Setting up agent skills..."
if gh skill --help &> /dev/null; then
    # AWS CDK の単体テストの書き分けガイド。更新するときは --pin のタグを変える
    gh skill install go-to-k/cdk-skills aws-cdk-unit-testing --pin v0.2.0 --agent claude-code --scope user --force > /dev/null 2>&1 \
        && echo "  ✅ aws-cdk-unit-testing installed" \
        || echo "  ⚠️  aws-cdk-unit-testing installation failed"
else
    echo "  ⚠️  gh skill not available, skipping agent skills setup"
fi

# 自作の Agent Skills（~/.agents/skills 経由で Claude Code と Codex にリンクする）
# adr: 決定を ADR に残すことを提案する
link_agent_skill "adr" "$DOTFILES_DIR/common/skills/adr"

# tech-article: 知見を技術記事にすることを提案する。スキルの実体は記事リポジトリ（非公開）にある
TECH_ARTICLES_DIR="$HOME/projects/tech-articles"
if [ ! -d "$TECH_ARTICLES_DIR" ]; then
    echo "Cloning tech-articles..."
    ensure_directory "$HOME/projects"
    gh repo clone sieg-zeon/tech-articles "$TECH_ARTICLES_DIR" > /dev/null 2>&1 \
        || echo "  ⚠️  tech-articles の clone に失敗しました（権限のある gh アカウントでログインすると入ります）"
fi
link_agent_skill "tech-article" "$TECH_ARTICLES_DIR/skills/tech-article"

# ccmanager configuration
setup_ccmanager "$DOTFILES_DIR/.ccmanager"

# claudecodeui (optional)
setup_claudecodeui "$HOME/projects"

echo ""
echo "--- AI Tools Setup Completed ---"
echo "🔗 Symbolic links:"
echo "   ~/.claude/CLAUDE.md → ~/dotfiles/common/development-rules.md"
echo "   ~/.claude/settings.json → ~/dotfiles/.claude/settings.json"
echo "   ~/.claude/hooks → ~/dotfiles/.claude/hooks"
echo "   ~/.config/ccmanager/config.json → ~/dotfiles/.ccmanager/config.json"
if [ -f "$DOTFILES_DIR/.ccmanager/config.json" ]; then
    echo "   ✅ ccmanager config file path: $DOTFILES_DIR/.ccmanager/config.json"
fi
echo ""
echo "✏️  To edit common rules:"
echo "   zed $DOTFILES_DIR/common/development-rules.md"
