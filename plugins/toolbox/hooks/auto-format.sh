#!/usr/bin/env bash
set -euo pipefail

# PostToolUse hook: auto-format files after Edit/Write (and Codex apply_patch).
# Detects file type, runs appropriate formatter if available.
# Non-blocking: skips silently if formatter not installed.

INPUT=$(cat -)
TOOL_NAME=$(echo "$INPUT" | jq -r '.tool_name // empty')

case "$TOOL_NAME" in
    Write|Edit|apply_patch) ;;
    *) exit 0 ;;
esac

# shellcheck source=touched-files.sh
source "$(dirname "$0")/touched-files.sh"

format_one() {
    local FILE_PATH="$1" EXT FORMATTED
    [ -n "$FILE_PATH" ] || return 0
    [ -f "$FILE_PATH" ] || return 0

    # --- Excluded directories ---
    case "$FILE_PATH" in
        */node_modules/*|*/vendor/*|*/.git/*|*/dist/*|*/build/*|*/__pycache__/*)
            return 0
            ;;
    esac

    # --- Format by extension ---
    EXT="${FILE_PATH##*.}"
    FORMATTED=false

    case "$EXT" in
        sh|bash)
            if command -v shfmt &>/dev/null; then
                shfmt -w -i 4 -ci "$FILE_PATH" 2>/dev/null && FORMATTED=true
            fi
            ;;
        fish)
            if command -v fish_indent &>/dev/null; then
                fish_indent -w "$FILE_PATH" 2>/dev/null && FORMATTED=true
            fi
            ;;
        js|jsx|ts|tsx|css|scss|html)
            if command -v prettier &>/dev/null; then
                prettier --write "$FILE_PATH" 2>/dev/null && FORMATTED=true
            fi
            ;;
        json)
            if command -v prettier &>/dev/null; then
                prettier --write "$FILE_PATH" 2>/dev/null && FORMATTED=true
            elif command -v jq &>/dev/null; then
                TMP=$(mktemp)
                if jq . "$FILE_PATH" > "$TMP" 2>/dev/null; then
                    mv "$TMP" "$FILE_PATH"
                    FORMATTED=true
                else
                    rm -f "$TMP"
                fi
            fi
            ;;
        py)
            if command -v ruff &>/dev/null; then
                ruff format "$FILE_PATH" 2>/dev/null && FORMATTED=true
            elif command -v black &>/dev/null; then
                black -q "$FILE_PATH" 2>/dev/null && FORMATTED=true
            fi
            ;;
        lua)
            if command -v stylua &>/dev/null; then
                stylua "$FILE_PATH" 2>/dev/null && FORMATTED=true
            fi
            ;;
        toml)
            if command -v taplo &>/dev/null; then
                taplo fmt "$FILE_PATH" 2>/dev/null && FORMATTED=true
            fi
            ;;
        yaml|yml)
            if command -v prettier &>/dev/null; then
                prettier --write "$FILE_PATH" 2>/dev/null && FORMATTED=true
            fi
            ;;
        rs)
            if command -v rustfmt &>/dev/null; then
                rustfmt "$FILE_PATH" 2>/dev/null && FORMATTED=true
            fi
            ;;
        go)
            if command -v gofmt &>/dev/null; then
                gofmt -w "$FILE_PATH" 2>/dev/null && FORMATTED=true
            fi
            ;;
    esac
}

while IFS= read -r F; do
    [ -n "$F" ] && { format_one "$F" || true; }
done < <(touched_files "$INPUT")

# Silent exit — no output needed
echo '{}'
