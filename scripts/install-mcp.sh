#!/bin/bash
# Builds the AutoRedact MCP server and command-line tool and installs them into ~/.local/bin.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release --product autoredact-mcp
swift build -c release --product autoredact-cli
BIN="$(swift build -c release --show-bin-path)"
DEST="$HOME/.local/bin"
mkdir -p "$DEST"
cp "$BIN/autoredact-mcp" "$BIN/autoredact-cli" "$DEST/"
# The name model lives in this bundle. Without it the tools still work, with rules only.
rm -rf "$DEST/AutoRedact_AutoRedactCore.bundle"
cp -R "$BIN/AutoRedact_AutoRedactCore.bundle" "$DEST/"

cat <<EOF
Installed $DEST/autoredact-mcp and $DEST/autoredact-cli

Claude Code:
  claude mcp add --scope user autoredact -- $DEST/autoredact-mcp

Claude desktop app: add this to "mcpServers" in
~/Library/Application Support/Claude/claude_desktop_config.json, then restart the app:
  "autoredact": { "command": "$DEST/autoredact-mcp" }
EOF
