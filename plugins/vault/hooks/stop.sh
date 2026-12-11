#!/usr/bin/env bash
set -euo pipefail

# Stop hook: block session close while notes wait in the vault inbox.
# Blocks with exit 2 and the message on stderr (shared snooze file ~/.cache/stop-hook-snooze, also honoured by the toolbox stop hook).

# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

# --- Snooze check ---
SNOOZE_FILE="${HOME}/.cache/stop-hook-snooze"
SNOOZE_TTL=1800
if [ -f "$SNOOZE_FILE" ]; then
    SNOOZE_TIME=$(cat "$SNOOZE_FILE" 2>/dev/null || echo 0)
    NOW=$(date +%s)
    if [ $(( NOW - SNOOZE_TIME )) -lt $SNOOZE_TTL ]; then
        exit 0
    fi
fi

PAYLOAD=$(cat 2>/dev/null || true)
# This stop already follows a stop-hook block: let it through, never loop.
[ "$(jq -r '.stop_hook_active // false' <<<"$PAYLOAD" 2>/dev/null)" = true ] && exit 0
SESSION_ID=$(jq -r '.session_id // empty' <<<"$PAYLOAD" 2>/dev/null || true)

# --- Vault inbox pending ---
[ -d "$VAULT_PATH/$INBOX_DIR" ] || exit 0
COUNT=$(grep -rlF "$PENDING_TAG" "$VAULT_PATH/$INBOX_DIR/"*.md 2>/dev/null | wc -l || true)
COUNT=$((COUNT + 0))
[ "$COUNT" -gt 0 ] || exit 0

# Report a given inbox count once per session; a new count is reported again.
if [ -n "$SESSION_ID" ]; then
    find "$STATE_DIR" -name 'notified-*' -mtime +1 -delete 2>/dev/null || true
    NOTIFIED="$STATE_DIR/notified-$SESSION_ID"
    [ "$(cat "$NOTIFIED" 2>/dev/null)" = "$COUNT" ] && exit 0
    echo "$COUNT" > "$NOTIFIED"
fi

INSTRUCTIONS="SESSION CLOSE - pending items detected. Triage them.

- INBOX: $COUNT note(s) pending review in vault $INBOX_DIR/

RULES:
1. INBOX items -> use AskUserQuestion to ask the user what to do (triage now, later, or skip).
2. Do NOT write the snooze file yourself: this report fires once per inbox count, the session can close after you handle it.
3. Then re-read your last message before this hook fired. If it was a question, re-present it. If it was a completion, session can close."

printf '%s\n' "$INSTRUCTIONS" >&2
exit 2
