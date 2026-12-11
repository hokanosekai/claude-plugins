#!/usr/bin/env bash
# Sourced by file hooks. touched_files <hook-input-json> prints one absolute path per line.
#
# Claude Code: Read/Edit/Write carry .tool_input.file_path.
# Codex: edits go through apply_patch, .tool_input.command holds the patch, paths sit in its
# "*** Add|Update|Delete File:" and "*** Move to:" headers, relative to .cwd.

touched_files() {
    local input="$1" fp cwd path
    fp=$(jq -r '.tool_input.file_path // empty' <<<"$input")
    if [ -n "$fp" ]; then
        printf '%s\n' "$fp"
        return
    fi
    [ "$(jq -r '.tool_name // empty' <<<"$input")" = "apply_patch" ] || return 0
    cwd=$(jq -r '.cwd // empty' <<<"$input")
    jq -r '.tool_input.command // empty' <<<"$input" \
        | sed -nE 's/^\*\*\* (Add File|Update File|Delete File|Move to): (.+)$/\2/p' \
        | while IFS= read -r path; do
            path="${path%"${path##*[![:space:]]}"}"
            case "$path" in
                /*|~*) printf '%s\n' "$path" ;;
                *) printf '%s\n' "${cwd:-$PWD}/$path" ;;
            esac
        done
}
