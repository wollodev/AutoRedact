#!/bin/bash
# Builds the Caviardo MCP server and command-line tool and installs them into ~/.local/bin.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release --product caviardo-mcp
swift build -c release --product caviardo-cli
BIN="$(swift build -c release --show-bin-path)"
DEST="$HOME/.local/bin"
mkdir -p "$DEST"
cp "$BIN/caviardo-mcp" "$BIN/caviardo-cli" "$DEST/"
# The model lives in this bundle. Without it the tools still work, with rules only.
rm -rf "$DEST/Caviardo_CaviardoCore.bundle"
cp -R "$BIN/Caviardo_CaviardoCore.bundle" "$DEST/"

cat <<EOF
Installed $DEST/caviardo-mcp and $DEST/caviardo-cli

Claude Code:
  claude mcp add --scope user caviardo -- $DEST/caviardo-mcp

Claude desktop app: add this to "mcpServers" in
~/Library/Application Support/Claude/claude_desktop_config.json, then restart the app:
  "caviardo": { "command": "$DEST/caviardo-mcp" }
EOF
