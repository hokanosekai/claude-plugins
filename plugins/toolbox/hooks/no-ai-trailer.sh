#!/usr/bin/env bash
set -uo pipefail

# PreToolUse hook (Bash): deny git commit / gh pr create / gh pr edit whose message carries an AI
# attribution: session trailer, session link, Claude co-author line, "Generated with Claude Code".
#
# Deny only, never rewrites the input (a rewrite is rejected in auto mode).
#
# Scope: only the message of the commit/PR command is scanned, not the whole command. The command is
# tokenized (quote-aware, heredoc-aware), split on ; & | ( ) newline, and for each git commit /
# gh pr create|edit segment the values of -m/--message, -F/--file, -b/--body, --body-file and -t/--title
# are collected. A grep for these patterns elsewhere in the command therefore passes.
# `-F -` / `--body-file -` also scans the heredoc bodies of the command. A missing -F file passes.
# rtk prefix, env assignments, `git -C dir`, `git -c k=v` and compound commands are handled.
# Without jq: allow.
#
# Opt-in: only active when the plugin option block_ai_trailer is true
# (CLAUDE_PLUGIN_OPTION_BLOCK_AI_TRAILER). Off by default: allow.

command -v jq >/dev/null 2>&1 || exit 0
[ "${CLAUDE_PLUGIN_OPTION_BLOCK_AI_TRAILER:-false}" = true ] || exit 0

INPUT=$(cat -)
COMMAND=$(jq -r '.tool_input.command // empty' <<<"$INPUT" 2>/dev/null) || exit 0
[ -n "$COMMAND" ] || exit 0
CWD=$(jq -r '.cwd // empty' <<<"$INPUT" 2>/dev/null)

case "$COMMAND" in
    *commit* | *"pr "*) ;;
    *) exit 0 ;;
esac

PATTERN='claude-session:|claude\.ai/code/session|co-authored-by:[[:space:]]*claude|co-authored-by:.*anthropic|generated with[[:space:]]+\[?claude code'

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

check_text() {
    if grep -Eiq -e "$PATTERN" <<<"$1"; then
        deny "Blocked: the $2 message carries an AI attribution (session trailer, session link, Claude co-author line or 'Generated with Claude Code'). Remove those lines and retry."
    fi
}

# --- Tokenizer: quote-aware, unquoted separators become SEP, heredoc bodies collected ---
SEP=$'\x01'
TOKENS=()
HERE_ALL=""
CUR=""
HAVE=0
QUOTE=""
PEND=()
flush() {
    if [ "$HAVE" = 1 ] || [ -n "$CUR" ]; then TOKENS+=("$CUR"); fi
    CUR=""
    HAVE=0
}
N=${#COMMAND}
for ((i = 0; i < N; i++)); do
    c="${COMMAND:i:1}"
    if [ -n "$QUOTE" ]; then
        if [ "$c" = "$QUOTE" ]; then
            QUOTE=""
        elif [ "$c" = "\\" ] && [ "$QUOTE" = '"' ]; then
            CUR+="${COMMAND:i+1:1}"
            i=$((i + 1))
        else
            CUR+="$c"
        fi
        continue
    fi
    case "$c" in
        '"' | "'") QUOTE="$c"; HAVE=1 ;;
        "\\") CUR+="${COMMAND:i+1:1}"; i=$((i + 1)) ;;
        '<')
            if [ "${COMMAND:i:2}" = "<<" ] && [ "${COMMAND:i:3}" != "<<<" ]; then
                flush
                j=$((i + 2))
                [ "${COMMAND:j:1}" = "-" ] && j=$((j + 1))
                while [ "${COMMAND:j:1}" = " " ] || [ "${COMMAND:j:1}" = $'\t' ]; do j=$((j + 1)); done
                D=""
                while [ $j -lt $N ]; do
                    d="${COMMAND:j:1}"
                    case "$d" in
                        '"' | "'") ;;
                        [A-Za-z0-9_]) D+="$d" ;;
                        *) break ;;
                    esac
                    j=$((j + 1))
                done
                [ -n "$D" ] && PEND+=("$D")
                i=$((j - 1))
            elif [ "${COMMAND:i:3}" = "<<<" ]; then
                flush; i=$((i + 2))
            else
                flush
            fi
            ;;
        $'\n')
            flush
            TOKENS+=("$SEP")
            if [ ${#PEND[@]} -gt 0 ]; then
                for D in "${PEND[@]}"; do
                    while [ $((i + 1)) -lt $N ]; do
                        rest="${COMMAND:i+1}"
                        line="${rest%%$'\n'*}"
                        if [ "$line" = "$rest" ]; then i=$N; else i=$((i + 1 + ${#line})); fi
                        t="${line#"${line%%[!$'\t']*}"}"
                        [ "$t" = "$D" ] && break
                        HERE_ALL+="$line"$'\n'
                    done
                done
                PEND=()
            fi
            ;;
        ';' | '&' | '|' | '(' | ')' | '`') flush; TOKENS+=("$SEP") ;;
        '>' | ' ' | $'\t') flush ;;
        *) CUR+="$c" ;;
    esac
done
flush

# --- Analyse one segment (words in SEG) ---
analyse() {
    local n=${#SEG[@]} k=0 kind="" w
    # skip env assignments and wrappers
    while [ $k -lt $n ]; do
        w="${SEG[k]}"
        if [[ "$w" =~ ^[A-Za-z_][A-Za-z0-9_]*= ]]; then k=$((k + 1)); continue; fi
        case "${w##*/}" in rtk | command | env | sudo | exec | time) k=$((k + 1)); continue ;; esac
        break
    done
    [ $k -lt $n ] || return 0
    case "${SEG[k]##*/}" in
        git)
            k=$((k + 1))
            while [ $k -lt $n ]; do
                case "${SEG[k]}" in
                    -C | -c | --git-dir | --work-tree | --namespace) k=$((k + 2)) ;;
                    -*) k=$((k + 1)) ;;
                    *) break ;;
                esac
            done
            [ $k -lt $n ] && [ "${SEG[k]}" = commit ] || return 0
            kind="git commit"
            ;;
        gh)
            k=$((k + 1))
            while [ $k -lt $n ]; do
                case "${SEG[k]}" in
                    -R | --repo) k=$((k + 2)) ;;
                    -*) k=$((k + 1)) ;;
                    *) break ;;
                esac
            done
            [ $((k + 1)) -lt $n ] && [ "${SEG[k]}" = pr ] || return 0
            case "${SEG[k + 1]}" in create | edit) ;; *) return 0 ;; esac
            kind="gh pr ${SEG[k + 1]}"
            k=$((k + 1))
            ;;
        *) return 0 ;;
    esac
    k=$((k + 1))

    local val file stdin=0 text=""
    while [ $k -lt $n ]; do
        w="${SEG[k]}"
        val=""
        isfile=0
        case "$w" in
            --message | --body | --title | -b | -t | -m) k=$((k + 1)); val="${SEG[k]-}" ;;
            --message=* | --body=* | --title=*) val="${w#*=}" ;;
            --file | --body-file | -F) k=$((k + 1)); val="${SEG[k]-}"; isfile=1 ;;
            --file=* | --body-file=*) val="${w#*=}"; isfile=1 ;;
            -F?*) val="${w#-F}"; isfile=1 ;;
            --*) ;;
            -[a-zA-Z][a-zA-Z]*)
                # short cluster ending in m (-am "msg") or attached value (-mmsg)
                case "$w" in
                    -*m) k=$((k + 1)); val="${SEG[k]-}" ;;
                    -m?*) val="${w#-m}" ;;
                esac
                ;;
        esac
        if [ "$isfile" = 1 ]; then
            if [ "$val" = "-" ]; then
                stdin=1
            elif [ -n "$val" ]; then
                file="$val"
                case "$file" in /*) ;; *) [ -n "$CWD" ] && file="$CWD/$file" ;; esac
                [ -f "$file" ] && [ -r "$file" ] && text+="$(cat -- "$file" 2>/dev/null)"$'\n'
            fi
        elif [ -n "$val" ]; then
            text+="$val"$'\n'
        fi
        k=$((k + 1))
    done
    [ "$stdin" = 1 ] && text+="$HERE_ALL"
    check_text "$text" "$kind"
}

SEG=()
for T in "${TOKENS[@]+"${TOKENS[@]}"}" "$SEP"; do
    if [ "$T" = "$SEP" ]; then
        [ ${#SEG[@]} -gt 0 ] && analyse
        SEG=()
    else
        SEG+=("$T")
    fi
done

exit 0
