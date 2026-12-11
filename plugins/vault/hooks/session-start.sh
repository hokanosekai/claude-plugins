#!/usr/bin/env bash
set -euo pipefail

# SessionStart hook: inject vault context for Claude.
# stdout is added as context to the conversation.

# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

LINES=()

if [ -d "$VAULT_PATH" ]; then
    LINES+=("Vault: $VAULT_PATH")

    # Inbox count
    INBOX_COUNT=0
    if [ -d "$VAULT_PATH/$INBOX_DIR" ]; then
        INBOX_COUNT=$(grep -rlF "$PENDING_TAG" "$VAULT_PATH/$INBOX_DIR/"*.md 2>/dev/null | wc -l || true)
        INBOX_COUNT=$((INBOX_COUNT + 0))
    fi
    if [ "$INBOX_COUNT" -gt 0 ]; then
        LINES+=("Inbox: $INBOX_COUNT note(s) pending review")
    else
        LINES+=("Inbox: clean")
    fi

    # Daily log (managed by the daily-vault MCP, folder and filename from the vault profile)
    TODAY=$(date +%Y-%m-%d)
    DAILY=$(daily_note_path "$TODAY")
    if [ -n "$DAILY" ] && [ -f "$DAILY" ]; then
        # Inject today's sessions so Claude knows what was already done
        SESSIONS=$(sed -n '/^## Sessions/,$ p' "$DAILY" 2>/dev/null | grep -E "^### " | sed 's/^### //' || true)
        if [ -n "$SESSIONS" ]; then
            LINES+=("Daily ($TODAY) - sessions so far:")
            while IFS= read -r s; do
                LINES+=("  - $s")
            done <<< "$SESSIONS"
        else
            LINES+=("Daily: exists but no sessions yet")
        fi
    else
        LINES+=("Daily: not created yet")
    fi
fi

if [ "$DAILY_LOG" = "true" ]; then
    LINES+=("Daily log: after significant work, log it via daily-vault append_session (2-3 bullets, no trivial actions)")
fi

# qmd reminder, at most once per day
if ! has_qmd; then
    TODAY="${TODAY:-$(date +%Y-%m-%d)}"
    MARKER="$STATE_DIR/qmd-reminder"
    if [ "$(cat "$MARKER" 2>/dev/null || true)" != "$TODAY" ]; then
        LINES+=("qmd not installed: semantic search degraded, run /vault-init --check")
        echo "$TODAY" > "$MARKER"
    fi
fi

echo "Session context:"
for LINE in "${LINES[@]}"; do
    echo "- $LINE"
done
