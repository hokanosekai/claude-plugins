#!/usr/bin/env bash
# PostToolUse hook: re-embed vault files after Write|Edit and vault MCP writes.
# Keeps qmd index fresh. Non-blocking (background).

# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
has_qmd || exit 0

INPUT=$(cat)
TOOL_NAME=$(echo "$INPUT" | jq -r '.tool_name // empty')

case "$TOOL_NAME" in
    Write|Edit|apply_patch)
        # shellcheck source=touched-files.sh
        . "$(dirname "${BASH_SOURCE[0]}")/touched-files.sh"
        # One vault .md among the touched files is enough to re-index.
        touched_files "$INPUT" | grep -q "^${VAULT_PATH}/.*\.md$" || exit 0
        ;;
    # MCP tools that write vault .md files server-side: CC never sees a
    # Write/Edit, so they'd silently bypass the re-index without this.
    # Plugin MCP tools are namespaced mcp__plugin_<plugin>_<server>__<tool>;
    # the bare mcp__<server>__ form is kept for user-scope installs.
    # Read-only MCP tools (get_*, list_*, search_*) fall through to exit.
    mcp__daily-vault__append_session|mcp__daily-vault__create_weekly|\
    mcp__plugin_*_daily-vault__append_session|mcp__plugin_*_daily-vault__create_weekly|\
    mcp__plugin_*_veille-vault__write_note|\
    mcp__veille-vault__write_note)
        ;;
    *) exit 0 ;;
esac

# Debounce: coalesce bursts of vault writes into ONE re-index.
# Each write stamps a marker; a backgrounded watcher waits 15s and
# runs only if no newer write arrived since (stamp unchanged).
# `qmd embed` has no --file flag and only vectorizes already-indexed
# docs, so `qmd update` (incremental) must run first.
STAMP="$STATE_DIR/qmd-embed.debounce"
TS=$(date +%s%N)
echo "$TS" > "$STAMP"
(
    sleep 15
    [ "$(cat "$STAMP" 2>/dev/null)" = "$TS" ] || exit 0
    qmd update && qmd embed
) &>/dev/null &
disown

echo '{}'
