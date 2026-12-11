#!/usr/bin/env bash
set -euo pipefail

# PreToolUse hook: block access to sensitive files.
# Denies Read/Edit/Write/Bash (and Codex apply_patch) on actual secrets, not code that mentions "key" or "secret".
#
# Strategy: block by DIRECTORY (where secrets live) not by FILENAME (too many false positives).
# Code files like apikey.go, secret_handler.py, token.ts are NOT secrets.
#
# Extra patterns come from the plugin option secrets_globs (CLAUDE_PLUGIN_OPTION_SECRETS_GLOBS).
# The value may arrive newline-separated, comma-separated or as a JSON array. Patterns are shell globs.

INPUT=$(cat -)
TOOL_NAME=$(echo "$INPUT" | jq -r '.tool_name // empty')

# --- Extra patterns from the plugin option ---
EXTRA=()
RAW="${CLAUDE_PLUGIN_OPTION_SECRETS_GLOBS:-}"
if [ -n "$RAW" ]; then
    if [[ "$RAW" == \[* ]] && jq -e 'type == "array"' <<<"$RAW" >/dev/null 2>&1; then
        RAW=$(jq -r '.[]' <<<"$RAW")
    fi
    while IFS= read -r LINE; do
        IFS=',' read -ra PARTS <<<"$LINE"
        for P in "${PARTS[@]}"; do
            P="${P#"${P%%[![:space:]]*}"}"
            P="${P%"${P##*[![:space:]]}"}"
            [ -n "$P" ] && EXTRA+=("${P/#\~/$HOME}")
        done
    done <<<"$RAW"
fi

matches_extra() {
    local path="$1" pat
    for pat in "${EXTRA[@]+"${EXTRA[@]}"}"; do
        # shellcheck disable=SC2254
        case "$path" in
            $pat) return 0 ;;
        esac
    done
    return 1
}

is_sensitive() {
    local path="$1"
    local expanded="${path/#\~/$HOME}"

    case "$expanded" in
        # --- Sensitive directories ---
        "$HOME"/.secrets/*|*/.secrets/*)       return 0 ;;
        "$HOME"/.ssh/id_*)
            case "$expanded" in *.pub) return 1 ;; *) return 0 ;; esac ;;
        "$HOME"/.gnupg/*)                      return 0 ;;

        # --- Actual secret files (by extension/name, not substring) ---
        *.pem|*.key|*.p12|*.pfx|*.kdbx)       return 0 ;;
        */.env)                                return 0 ;;
        */.env.*)
            case "$expanded" in
                *.env.example|*.env.template|*.env.sample) return 1 ;;
                *) return 0 ;;
            esac ;;

        # --- Tool credentials ---
        */.claude/.credentials.json|*/.cargo/credentials.toml|*/.config/context7/credentials.json) return 0 ;;
        */.netrc|*/.aws/credentials)           return 0 ;;

        # --- System secrets ---
        /etc/shadow|/etc/gshadow)              return 0 ;;
    esac
    matches_extra "$expanded"
}

deny() {
    local reason="$1"
    jq -n --arg reason "$reason" '{
        "hookSpecificOutput": {
            "hookEventName": "PreToolUse",
            "permissionDecision": "deny",
            "permissionDecisionReason": $reason
        }
    }'
    exit 0
}

case "$TOOL_NAME" in
    Read|Edit|Write|apply_patch)
        # shellcheck source=touched-files.sh
        source "$(dirname "$0")/touched-files.sh"
        while IFS= read -r FILE_PATH; do
            [ -n "$FILE_PATH" ] || continue
            if is_sensitive "$FILE_PATH"; then
                deny "Blocked: '$FILE_PATH' is a secret/credential file."
            fi
        done < <(touched_files "$INPUT")
        ;;

    Bash)
        COMMAND=$(echo "$INPUT" | jq -r '.tool_input.command // empty')
        [ -n "$COMMAND" ] || exit 0

        # Only a whole-command simple ls / test -f is exempt (existence checks, no content read).
        # Any chaining, substitution, redirection or newline disables the exemption.
        SIMPLE=0
        case "$COMMAND" in
            *[';&|<>`']*|*'$('*|*$'\n'*) ;;
            "ls"|"ls "*|"test -f "*|"[ -f "*) SIMPLE=1 ;;
        esac
        [ "$SIMPLE" = 1 ] && exit 0

        # Direct references to secret directories anywhere in the command
        SENSITIVE_DIRS=(
            "$HOME/.secrets"
            ".secrets/"
            ".ssh/id_"
            ".gnupg/"
            "/etc/shadow"
        )

        # Check one shell word: directory substrings, then is_sensitive (includes extra globs)
        scan_word() {
            local w="$1" pat cand
            for pat in "${SENSITIVE_DIRS[@]}"; do
                case "$w" in
                    *"$pat"*) deny "Blocked: command references sensitive path ('$pat')." ;;
                esac
            done
            for cand in "$w" "${w#*=}" "${w#@}"; do
                [ -n "$cand" ] || continue
                cand="${cand/#\~/$HOME}"
                # bare names (.env, id.pem) get a ./ so the */ patterns match
                case "$cand" in
                    */*) ;;
                    *)
                        # a bare *.key word (ui.key) that is no file here is not a secret
                        if [[ "$cand" == *.key ]] && [ "$HAS_CD" = 0 ] && [ ! -e "$HOOK_CWD/$cand" ]; then continue; fi
                        cand="./$cand" ;;
                esac
                if is_sensitive "$cand"; then
                    deny "Blocked: command references a protected path ('$w')."
                fi
            done
        }

        # Prose (message values, echo/printf args) is not scanned, unless it embeds a
        # command substitution: then its words are scanned like any other.
        scan_prose() {
            local t="$1" w
            case "$t" in
                *'$('*|*'`'*)
                    t="${t//[;&|()<>\`]/ }"
                    for w in ${t//$'\n'/ }; do scan_word "${w//[\"\']/}"; done ;;
            esac
        }

        # 1. Drop heredoc bodies (not when fed to a shell or interpreter)
        STRIPPED=""
        DELIM=""
        while IFS= read -r LINE; do
            if [ -n "$DELIM" ]; then
                LINE="${LINE#"${LINE%%[!$'\t']*}"}"
                [ "$LINE" = "$DELIM" ] && DELIM=""
                continue
            fi
            STRIPPED+="$LINE"$'\n'
            if [[ "$LINE" =~ (^|[^[:alnum:]_/.-])(ba|z|fi|da|k)?sh([[:space:]]|$)|python|node|perl|ruby|eval|ssh|xargs ]]; then
                :
            elif [[ "$LINE" != *'<<<'* ]] && [[ "$LINE" =~ \<\<-?[[:space:]]*[\"\']?([A-Za-z_][A-Za-z0-9_]*) ]]; then
                DELIM="${BASH_REMATCH[1]}"
            fi
        done <<<"$COMMAND"

        # 2. Quote-aware tokenizer; unquoted separators become SEP tokens
        SEP=$'\x01'
        TOKENS=()
        CUR=""
        HAVE=0
        QUOTE=""
        flush() {
            if [ "$HAVE" = 1 ] || [ -n "$CUR" ]; then TOKENS+=("$CUR"); fi
            CUR=""
            HAVE=0
        }
        for ((i = 0; i < ${#STRIPPED}; i++)); do
            c="${STRIPPED:i:1}"
            if [ -n "$QUOTE" ]; then
                if [ "$c" = "$QUOTE" ]; then
                    QUOTE=""
                elif [ "$c" = "\\" ] && [ "$QUOTE" = '"' ]; then
                    CUR+="${STRIPPED:i+1:1}"
                    i=$((i + 1))
                else
                    CUR+="$c"
                fi
                continue
            fi
            case "$c" in
                '"' | "'") QUOTE="$c"; HAVE=1 ;;
                "\\") CUR+="${STRIPPED:i+1:1}"; i=$((i + 1)) ;;
                ';' | '&' | '|' | '(' | ')' | '`' | $'\n') flush; TOKENS+=("$SEP") ;;
                '<' | '>' | ' ' | $'\t') flush ;;
                *) CUR+="$c" ;;
            esac
        done
        flush

        # cwd for bare-word existence checks; a cd/pushd makes it unreliable
        HOOK_CWD=$(echo "$INPUT" | jq -r '.cwd // empty')
        HOOK_CWD="${HOOK_CWD:-$PWD}"
        HAS_CD=0
        for T in "${TOKENS[@]+"${TOKENS[@]}"}"; do
            case "$T" in cd|pushd) HAS_CD=1 ;; esac
        done

        # 3. Walk the tokens
        ATSTART=1
        SKIPNEXT=0
        SKIPREST=0
        for T in "${TOKENS[@]+"${TOKENS[@]}"}"; do
            if [ "$T" = "$SEP" ]; then
                ATSTART=1; SKIPNEXT=0; SKIPREST=0
                continue
            fi
            if [ "$SKIPREST" = 1 ] || [ "$SKIPNEXT" = 1 ]; then
                SKIPNEXT=0
                scan_prose "$T"
                continue
            fi
            if [ "$ATSTART" = 1 ]; then
                if [[ "$T" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; then
                    scan_word "$T"
                    continue
                fi
                ATSTART=0
                case "${T##*/}" in echo | printf) SKIPREST=1 ;; esac
                scan_word "$T"
                continue
            fi
            case "$T" in
                -m | --message | --title | --body | -[a-zA-Z]*m) SKIPNEXT=1; continue ;;
                --message=* | --title=* | --body=*) scan_prose "$T"; continue ;;
            esac
            scan_word "$T"
        done
        ;;
esac

exit 0
