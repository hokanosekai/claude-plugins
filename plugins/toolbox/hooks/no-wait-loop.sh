#!/usr/bin/env bash
set -euo pipefail

# PreToolUse hook (Bash): deny hand-written wait loops that can hang for days.
#   - `while|until pgrep -f ...`: pgrep -f matches the loop's own command line, never ends.
#   - `while|until ...; do sleep ...` without `timeout`: no bound if the awaited marker never shows up.
# Use run_in_background + completion notification, or Monitor with an until-condition.

INPUT=$(cat -)
COMMAND=$(echo "$INPUT" | jq -r '.tool_input.command // empty')
[ -n "$COMMAND" ] || exit 0

# Flatten newlines so multi-line loops match as one line
FLAT=$(printf '%s' "$COMMAND" | tr '\n' ';')

deny() {
    jq -n --arg reason "$1" '{
        "hookSpecificOutput": {
            "hookEventName": "PreToolUse",
            "permissionDecision": "deny",
            "permissionDecisionReason": $reason
        }
    }'
    exit 0
}

if grep -Eq '(^|[;&|( ])(while|until)[[:space:]]+(!+[[:space:]]+)?pgrep[[:space:]]+(-[a-zA-Z]*f|--full)' <<<"$FLAT"; then
    deny "Blocked: 'while/until pgrep -f' matches its own command line and never ends. Use run_in_background and wait for the completion notification, or Monitor with an until-condition. If unavoidable: use a PID, 'pgrep -x' or the '[p]attern' trick, bounded by 'timeout 900'."
fi

if grep -Eq '(^|[;&|( ])(while|until)[[:space:]].*;[[:space:]]*do[[:space:]]+sleep' <<<"$FLAT" \
    && ! grep -Eq '(^|[;&|( ])timeout[[:space:]]' <<<"$FLAT"; then
    deny "Blocked: unbounded sleep loop. Use run_in_background and wait for the completion notification, or Monitor with an until-condition. If a shell wait is unavoidable, bound it ('timeout 900 ...' or an iteration cap)."
fi

exit 0
