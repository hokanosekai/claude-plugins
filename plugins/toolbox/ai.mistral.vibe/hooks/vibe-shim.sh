#!/usr/bin/env bash
# Bridge a Claude Code hook script to Vibe's hook protocol.
#
#   Vibe event      Claude event       Claude output understood
#   pre_tool        PreToolUse         hookSpecificOutput.permissionDecision "deny",
#                                      hookSpecificOutput.updatedInput, exit 2
#   post_tool       PostToolUse        plain stdout, hookSpecificOutput.additionalContext
#   post_agent      Stop               plain stdout, decision "block", exit 2
#   session_start   SessionStart       plain stdout, hookSpecificOutput.additionalContext
#
# Vibe treats free-form stdout as a hook failure, so plain text is always
# wrapped into hook_specific_output.additional_context.
#
# Usage: vibe-shim.sh <event> <path-to-claude-hook-script>
# Fails open: any shim error lets Vibe carry on, matching Vibe's default.
# Exit 2 from the Claude script is a deliberate block, as in Claude Code.

set -uo pipefail

EVENT="${1:?usage: vibe-shim.sh <event> <claude-hook-script>}"
ORIG="${2:?usage: vibe-shim.sh <event> <claude-hook-script>}"
[ -x "$ORIG" ] || exit 0

INPUT=$(cat -)

# Claude scripts resolve their own files from CLAUDE_PLUGIN_ROOT (<plugin>/hooks/x.sh).
export CLAUDE_PLUGIN_ROOT="${CLAUDE_PLUGIN_ROOT:-$(dirname "$(dirname "$(readlink -f "$ORIG")")")}"
CWD=$(jq -r '.cwd // empty' <<<"$INPUT" 2>/dev/null)
export CLAUDE_PROJECT_DIR="${CLAUDE_PROJECT_DIR:-${CWD:-$PWD}}"

COMMON='session_id: (.session_id // ""), transcript_path: (.transcript_path // ""), cwd: (.cwd // "")'

claude_tool_name() {
    case "$1" in
        *read_file*)   printf 'Read' ;;
        *write_file*)  printf 'Write' ;;
        *edit*)        printf 'Edit' ;;
        *bash*|*process*|*git_bash*|*powershell*) printf 'Bash' ;;
        *)             return 1 ;;
    esac
}

case "$EVENT" in
    pre_tool)
        CLAUDE_TOOL=$(claude_tool_name "$(jq -r '.tool_name // empty' <<<"$INPUT" 2>/dev/null)") || exit 0
        PAYLOAD=$(jq -c --arg t "$CLAUDE_TOOL" "{$COMMON, hook_event_name: \"PreToolUse\",
            tool_name: \$t, tool_input: (.tool_input // {})}" <<<"$INPUT" 2>/dev/null) || exit 0
        ;;
    post_tool)
        CLAUDE_TOOL=$(claude_tool_name "$(jq -r '.tool_name // empty' <<<"$INPUT" 2>/dev/null)") || exit 0
        PAYLOAD=$(jq -c --arg t "$CLAUDE_TOOL" "{$COMMON, hook_event_name: \"PostToolUse\",
            tool_name: \$t, tool_input: (.tool_input // {}),
            tool_response: (.tool_output // null)}" <<<"$INPUT" 2>/dev/null) || exit 0
        ;;
    post_agent)
        PAYLOAD=$(jq -c "{$COMMON, hook_event_name: \"Stop\", stop_hook_active: false}" <<<"$INPUT" 2>/dev/null) || exit 0
        ;;
    pre_agent)
        PAYLOAD=$(jq -c "{$COMMON, hook_event_name: \"UserPromptSubmit\",
            prompt: (.prompt // \"\")}" <<<"$INPUT" 2>/dev/null) || exit 0
        ;;
    session_start)
        PAYLOAD=$(jq -c "{$COMMON, hook_event_name: \"SessionStart\",
            source: (.source // \"startup\"), model: (.model // \"\")}" <<<"$INPUT" 2>/dev/null) || exit 0
        ;;
    *) exit 0 ;;
esac

ERR_FILE=$(mktemp) || exit 0
trap 'rm -f "$ERR_FILE"' EXIT
OUT=$(printf '%s' "$PAYLOAD" | "$ORIG" 2>"$ERR_FILE")
RC=$?

# Exit 2 = block in Claude Code; stderr carries the reason.
if [ "$RC" -eq 2 ] && [ "$EVENT" != "session_start" ]; then
    jq -cn --arg r "$(head -c 2000 "$ERR_FILE")" \
        '{decision: "deny", reason: (if $r == "" then "blocked by hook" else $r end)}'
    exit 0
fi
[ "$RC" -eq 0 ] || exit 0
[ -n "$OUT" ] || exit 0

# Claude JSON output, or plain text to pass on as context.
if jq -e 'type == "object"' <<<"$OUT" >/dev/null 2>&1; then
    jq -c --arg ev "$EVENT" '
        .hookSpecificOutput as $h
        | if $ev == "pre_tool" then
              if ($h.permissionDecision // "") == "deny" then
                  {decision: "deny", reason: ($h.permissionDecisionReason // "denied by hook")}
              elif ($h.updatedInput // null) != null then
                  {hook_specific_output: {tool_input: $h.updatedInput}}
              else empty end
          elif ($h.additionalContext // "") != "" then
              {hook_specific_output: {additional_context: $h.additionalContext}}
          elif (.decision // "") == "block" then
              {decision: "deny", reason: (.reason // "blocked by hook")}
          else empty end
    ' <<<"$OUT" 2>/dev/null || exit 0
elif [ "$EVENT" != "pre_tool" ]; then
    jq -cn --arg c "$OUT" '{hook_specific_output: {additional_context: $c}}'
fi

exit 0
