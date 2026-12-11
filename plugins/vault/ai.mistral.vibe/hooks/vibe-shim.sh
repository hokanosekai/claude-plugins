#!/usr/bin/env bash
# Vibe protocol shim for the vault plugin's Claude Code hooks.
#
# Vibe and Claude Code disagree on two things:
#   - tool names: Vibe sends `file_system.edit` / `mcp_daily_vault.append_session`,
#     Claude sends `Edit` / `mcp__daily-vault__append_session` (or the plugin form
#     `mcp__plugin_vault_daily-vault__append_session`; qmd-embed.sh accepts both).
#   - blocking: Claude blocks with exit 2 (stderr is the reason), Vibe blocks
#     with {"decision": "deny", "reason": ...} on stdout and exit 0. Running a
#     Claude guard unshimmed would turn every block into a silent allow.
#
# Usage: vibe-shim.sh <event> <script> [args...]
#   event: session_start | post_tool | post_agent | pre_tool

set -uo pipefail

EVENT="${1:?event required}"
SCRIPT="${2:?script required}"
shift 2

PAYLOAD=$(cat)

# --- Vibe tool name -> Claude tool name -------------------------------------
translate_tool() {
    local name="$1" op rest server tool
    case "$name" in
        file_system.*)
            op="${name#file_system.}"
            op="${op%_file}"
            printf '%s%s' "$(printf '%s' "${op:0:1}" | tr '[:lower:]' '[:upper:]')" "${op:1}"
            ;;
        mcp_*.*)
            rest="${name#mcp_}"
            server="${rest%%.*}"
            tool="${rest#*.}"
            printf 'mcp__%s__%s' "${server//_/-}" "$tool"
            ;;
        *) printf '%s' "$name" ;;
    esac
}

TOOL_NAME=$(printf '%s' "$PAYLOAD" | jq -r '.tool_name // empty' 2>/dev/null || true)
if [ -n "$TOOL_NAME" ]; then
    CLAUDE_TOOL=$(translate_tool "$TOOL_NAME")
    REWRITTEN=$(printf '%s' "$PAYLOAD" | jq --arg t "$CLAUDE_TOOL" '.tool_name = $t' 2>/dev/null || true)
    [ -n "$REWRITTEN" ] && PAYLOAD="$REWRITTEN"
fi

# --- run the Claude hook ----------------------------------------------------
STDERR_FILE=$(mktemp)
trap 'rm -f "$STDERR_FILE"' EXIT

STDOUT=$(printf '%s' "$PAYLOAD" | "$SCRIPT" "$@" 2>"$STDERR_FILE")
STATUS=$?
STDERR_TEXT=$(cat "$STDERR_FILE")

# --- Claude result -> Vibe result -------------------------------------------
if [ "$STATUS" -eq 2 ]; then
    jq -n --arg r "$STDERR_TEXT" '{decision: "deny", reason: $r}'
    exit 0
fi

if [ "$STATUS" -ne 0 ]; then
    # A crashing hook must not silently allow: surface it as a Vibe failure.
    printf '%s' "$STDERR_TEXT" >&2
    exit "$STATUS"
fi

if [ -z "${STDOUT//[[:space:]]/}" ]; then
    exit 0
fi

if printf '%s' "$STDOUT" | jq -e 'type == "object"' >/dev/null 2>&1; then
    printf '%s' "$STDOUT" | jq -c '
        if .decision == "block" then
            {decision: "deny", reason: (.reason // "blocked by a vault hook")}
        elif (.hookSpecificOutput.additionalContext? // "") != "" then
            {hook_specific_output: {additional_context: .hookSpecificOutput.additionalContext}}
        else
            {}
        end
    '
    exit 0
fi

# Plain text: context for session_start, noise everywhere else.
if [ "$EVENT" = "session_start" ]; then
    jq -n --arg c "$STDOUT" '{hook_specific_output: {additional_context: $c}}'
fi
exit 0
