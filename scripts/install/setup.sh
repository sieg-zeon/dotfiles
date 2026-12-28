#!/bin/bash
# Main setup script that orchestrates all installation steps

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES_DIR="$(cd "$SCRIPT_DIR/../.." && pwd)"

echo "=== Starting dotfiles setup ==="
echo "Dotfiles directory: $DOTFILES_DIR"

# 1. Homebrew and packages
source "$SCRIPT_DIR/brew.sh"

# 2. Symbolic links
source "$SCRIPT_DIR/symlinks.sh"

# 3. Development tools
source "$SCRIPT_DIR/dev-tools.sh"

# 4. AI tools
source "$SCRIPT_DIR/ai-tools.sh"

# 5. Raycast extensions（Node.js が必要なので dev-tools の後）
source "$SCRIPT_DIR/raycast.sh"

# 6. Secrets (機密情報)
source "$SCRIPT_DIR/secrets.sh"

# 7. Mac 健康診断の定期実行（launchd に登録）
# 変数名が衝突するので source せず、別プロセスで実行する
bash "$DOTFILES_DIR/scripts/mac-health/install.sh"

echo "=== All setup completed successfully! ==="
echo "Please restart your terminal or run: source ~/.zshrc"
