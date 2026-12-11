#!/usr/bin/env bash
set -euo pipefail

# PreToolUse hook on Bash: wraps the command so its stdout+stderr pass through
# redact-secrets before Claude sees them. The file system is untouched —
# redaction only affects what comes back as tool_response.
#
# Wrap shape: ( ORIG ) 2>&1 | redact-secrets; exit ${PIPESTATUS[0]}
# Preserves original exit code so Claude still sees failures.

INPUT=$(cat -)
TOOL_NAME=$(echo "$INPUT" | jq -r '.tool_name // empty')
[ "$TOOL_NAME" = "Bash" ] || exit 0

# Auto mode: the classifier rejects calls whose input a hook changed after review.
# Redaction is done by redact-bash-post.sh (PostToolUse) instead.
[ "$(echo "$INPUT" | jq -r '.permission_mode // empty')" = "auto" ] && exit 0

CMD=$(echo "$INPUT" | jq -r '.tool_input.command // empty')
[ -n "$CMD" ] || exit 0

REDACTOR="$(dirname "${BASH_SOURCE[0]}")/redact-secrets"
[ -x "$REDACTOR" ] || exit 0

# Skip if already wrapped (idempotent across hook re-runs)
case "$CMD" in
    *redact-secrets*) exit 0 ;;
esac

# Skip patterns that don't play well with subshell wrapping:
#  - background jobs (& at end)
#  - exec replacements
#  - already-piped-to-file with no stdout we'd care about
TRIMMED="${CMD%"${CMD##*[![:space:]]}"}"
case "$TRIMMED" in
    *\&) exit 0 ;;
    "exec "*) exit 0 ;;
esac

WRAPPED="( $CMD ) 2>&1 | $(printf "%q" "$REDACTOR"); exit \${PIPESTATUS[0]}"

UPDATED_INPUT=$(echo "$INPUT" | jq -c --arg cmd "$WRAPPED" '.tool_input | .command = $cmd')

jq -n --argjson updated "$UPDATED_INPUT" '{
    "hookSpecificOutput": {
        "hookEventName": "PreToolUse",
        "updatedInput": $updated
    }
}'
