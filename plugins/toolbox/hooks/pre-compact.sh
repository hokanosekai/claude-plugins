#!/usr/bin/env bash
# PreCompact hook: persist working context before compaction.
# Saves local snapshot in ${CLAUDE_PLUGIN_DATA}/context/

set -euo pipefail

CACHE_DIR="${CLAUDE_PLUGIN_DATA:-$HOME/.cache/claude-toolbox}/context"
mkdir -p "$CACHE_DIR"

INPUT=$(cat)

SUMMARY=$(echo "$INPUT" | jq -r '.conversation_summary // empty' 2>/dev/null)
TOOL_COUNT=$(echo "$INPUT" | jq -r '.tool_use_count // "unknown"' 2>/dev/null)
SESSION_ID=$(echo "$INPUT" | jq -r '.session_id // "unknown"' 2>/dev/null)

# Local snapshot
SNAPSHOT="${CACHE_DIR}/pre-compact-$(date +%Y%m%d-%H%M%S).md"
cat > "$SNAPSHOT" << EOF
---
session: ${SESSION_ID}
tool_calls: ${TOOL_COUNT}
timestamp: $(date -Iseconds)
---

# Pre-Compact Context Snapshot

${SUMMARY:-No summary available from hook input.}
EOF

# Keep only last 10 snapshots
ls -t "$CACHE_DIR"/pre-compact-*.md 2>/dev/null | tail -n +11 | xargs rm -f 2>/dev/null

echo '{}'
