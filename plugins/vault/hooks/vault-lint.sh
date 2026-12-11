#!/usr/bin/env bash
set -euo pipefail

# PostToolUse hook: lint vault notes after Edit/Write (and Codex apply_patch).
# Checks frontmatter against rules (vault-frontmatter, vault-tags, vault-governance).
# Non-blocking: feeds issues back to Claude for correction.

# shellcheck source=lib.sh
. "$(dirname "${BASH_SOURCE[0]}")/lib.sh"

INPUT=$(cat -)
TOOL_NAME=$(echo "$INPUT" | jq -r '.tool_name // empty')

case "$TOOL_NAME" in
    Write|Edit|apply_patch) ;;
    *) exit 0 ;;
esac

# shellcheck source=touched-files.sh
. "$(dirname "${BASH_SOURCE[0]}")/touched-files.sh"

REPORT=""

# lint_one <path>: appends the file issues to REPORT.
lint_one() {
    local FILE_PATH="$1" FRONTMATTER REQUIRED FIELD TYPE ALLOWED ALIASES ALIAS_TO FOUND A TAGS_BLOCK PREFIXES UNKNOWN TAG PFX U BAD_TAGS BODY INLINE_TAGS CREATED I MSG
    local -a ISSUES=()
    [ -n "$FILE_PATH" ] || return 0

    # Only lint files inside the vault
    case "$FILE_PATH" in
        "$VAULT_PATH"*) ;;
        *) return 0 ;;
    esac

    # Only lint .md files
    case "$FILE_PATH" in
        *.md) ;;
        *) return 0 ;;
    esac

    # Skip templates, assets, obsidian config
    case "$FILE_PATH" in
        */_templates/*|*/_assets/*|*/.obsidian/*) return 0 ;;
    esac

    [ -f "$FILE_PATH" ] || return 0

    # --- Extract frontmatter ---
    # Check for YAML frontmatter block
    if ! head -1 "$FILE_PATH" | grep -q "^---$"; then
        # Can not check further without frontmatter
        REPORT+="Vault lint issues in $(basename "$FILE_PATH"):"$'\n'"  - ERROR: No YAML frontmatter found"$'\n'
        return 0
    fi

    # Extract frontmatter content (between first and second ---)
    FRONTMATTER=$(sed -n '2,/^---$/p' "$FILE_PATH" | sed '$d')

    # --- Required fields ---
    REQUIRED=$(profile_get '.frontmatter.required | join(" ")' "title created type tags")
    for FIELD in $REQUIRED; do
        if ! echo "$FRONTMATTER" | grep -q "^${FIELD}:"; then
            ISSUES+=("ERROR: Missing required field '$FIELD'")
        fi
    done

    # --- Type validation ---
    TYPE=$(echo "$FRONTMATTER" | { grep '^type:' || true; } | sed 's/^type:[[:space:]]*//' | tr -d "'" | tr -d '"')
    if [ -n "$TYPE" ]; then
        ALLOWED=$(profile_get '.types | join(" ")' "project knowledge log course company person personal hub bug spec plan status")
        ALIASES=$(profile_get '.typeAliases // {} | to_entries | map("\(.key)=\(.value)") | join(" ")' "")
        ALIAS_TO=""
        for A in $ALIASES; do
            [ "${A%%=*}" = "$TYPE" ] && ALIAS_TO="${A#*=}"
        done
        FOUND=false
        for A in $ALLOWED; do
            if [ "$TYPE" = "$A" ]; then
                FOUND=true
                break
            fi
        done
        if [ "$FOUND" = false ]; then
            if [ -n "$ALIAS_TO" ]; then
                ISSUES+=("ERROR: Type '$TYPE' is deprecated, use '$ALIAS_TO'")
            else
                ISSUES+=("ERROR: Unknown type '$TYPE', allowed: $ALLOWED")
            fi
        fi
    fi

    # --- Tags validation ---
    TAGS_BLOCK=$(echo "$FRONTMATTER" | sed -n '/^tags:/,/^[a-zA-Z]/p' | grep '^ *-' || true)

    # Check for deprecated type/ prefix
    if echo "$TAGS_BLOCK" | grep -q 'type/'; then
        ISSUES+=("ERROR: Forbidden 'type/' tag prefix found - remove it (use 'type:' field instead)")
    fi

    # Check for deprecated source/ prefix (legacy default only; a vault profile owns its prefix list)
    if [ ! -f "$STATE_DIR/vault-profile.json" ] && echo "$TAGS_BLOCK" | grep -q 'source/'; then
        ISSUES+=("ERROR: Forbidden 'source/' tag prefix found - remove it (use 'source:' field instead)")
    fi

    # Check tag prefixes against the vault profile (warning only)
    PREFIXES=$(profile_get '.tagPrefixes | join(" ")' "")
    if [ -n "$PREFIXES" ] && [ -n "$TAGS_BLOCK" ]; then
        UNKNOWN=""
        while IFS= read -r TAG; do
            TAG=$(echo "$TAG" | sed -E "s/^[[:space:]]*-[[:space:]]*//; s/^[\"']//; s/[\"']?[[:space:]]*$//; s/^#//")
            case "$TAG" in
                "[["*|type/*|source/*) continue ;;
                */*) ;;
                *) continue ;;
            esac
            PFX="${TAG%%/*}"
            case " $PREFIXES $UNKNOWN " in
                *" $PFX "*) ;;
                *) UNKNOWN+="$PFX " ;;
            esac
        done <<< "$TAGS_BLOCK"
        for U in $UNKNOWN; do
            case " $PREFIXES " in
                *" $U "*) ;;
                *) ISSUES+=("WARNING: Unknown tag prefix '$U/' (reserved: $PREFIXES)") ;;
            esac
        done
    fi

    # Check for wikilinks in tags
    if echo "$TAGS_BLOCK" | grep -q '\[\['; then
        ISSUES+=("ERROR: Wikilinks found in tags - move to 'links:' field or convert to kebab-case free tag")
    fi

    # Check for uppercase in tags
    if [ -n "$TAGS_BLOCK" ]; then
        if echo "$TAGS_BLOCK" | grep -qP -e '- .*[A-Z]'; then
            ISSUES+=("WARNING: Tags must be lowercase kebab-case")
        fi
        BAD_TAGS=$(echo "$TAGS_BLOCK" | grep -P -e '- \S+\s+\S+' || true)
        if [ -n "$BAD_TAGS" ]; then
            ISSUES+=("WARNING: Tags must not contain spaces - use kebab-case")
        fi
    fi

    # --- Inline tags in body ---
    BODY=$(sed '1,/^---$/d' "$FILE_PATH" | sed '1,/^---$/d')
    if echo "$BODY" | grep -qP '(?<!\[)#[a-zA-Z][a-zA-Z0-9_/-]+' 2>/dev/null; then
        # Exclude markdown headings (## ) and code blocks
        INLINE_TAGS=$(echo "$BODY" | grep -vP '^\s*#|^\s*```' | grep -oP '(?<!\[)#[a-zA-Z][a-zA-Z0-9_/-]+' | head -5 || true)
        if [ -n "$INLINE_TAGS" ]; then
            ISSUES+=("WARNING: Inline tags found in body - use frontmatter tags only")
        fi
    fi

    # --- Created date format ---
    CREATED=$(echo "$FRONTMATTER" | { grep '^created:' || true; } | sed "s/^created:[[:space:]]*//" | tr -d "'" | tr -d '"')
    if [ -n "$CREATED" ]; then
        if ! echo "$CREATED" | grep -qP '^\d{4}-\d{2}-\d{2}$'; then
            ISSUES+=("WARNING: 'created' should be ISO 8601 format (YYYY-MM-DD), got '$CREATED'")
        fi
    fi

    if [ ${#ISSUES[@]} -gt 0 ]; then
        MSG="Vault lint issues in $(basename "$FILE_PATH"):"
        for I in "${ISSUES[@]}"; do
            MSG+=$'\n'"  - $I"
        done
        REPORT+="$MSG"$'\n'
    fi
}

while IFS= read -r F; do
    lint_one "$F"
done < <(touched_files "$INPUT")

if [ -n "$REPORT" ]; then
    REPORT+="Fix these issues to comply with vault rules (vault-frontmatter, vault-tags)."
    jq -n --arg reason "$REPORT" '{
        "decision": "block",
        "reason": $reason
    }'
else
    echo '{}'
fi
