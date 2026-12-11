#!/usr/bin/env bash
set -euo pipefail

# Stop hook: persist session snapshot + check pending items before close.
# 1. Save session snapshot (local cache)
# 2. Check pending items (git, worktrees)

ITEMS=()
# Dirty-repo behavior comes from the plugin option stop_git_check (CLAUDE_PLUGIN_OPTION_STOP_GIT_CHECK):
#   off (default)  ignore uncommitted changes
#   ask            report them and ask the user what to do
#   commit         tell Claude to stage and commit its own changes, ask only about the rest
STOP_GIT_CHECK="${CLAUDE_PLUGIN_OPTION_STOP_GIT_CHECK:-off}"
case "$STOP_GIT_CHECK" in off | ask | commit) ;; *) STOP_GIT_CHECK=off ;; esac
SESSIONS_DIR="${CLAUDE_PLUGIN_DATA:-$HOME/.cache/claude-toolbox}/sessions"
mkdir -p "$SESSIONS_DIR"

# --- Read stdin for session context ---
STDIN_PAYLOAD=""
if [ ! -t 0 ]; then
    STDIN_PAYLOAD="$(cat || true)"
fi

SESSION_ID=""
SUMMARY=""
TRANSCRIPT_PATH=""
STOP_HOOK_ACTIVE=false
if [ -n "$STDIN_PAYLOAD" ] && command -v jq >/dev/null 2>&1; then
    SESSION_ID=$(printf '%s' "$STDIN_PAYLOAD" | jq -r '.session_id // empty' 2>/dev/null || true)
    STOP_HOOK_ACTIVE=$(printf '%s' "$STDIN_PAYLOAD" | jq -r '.stop_hook_active // false' 2>/dev/null || echo false)
    SUMMARY=$(printf '%s' "$STDIN_PAYLOAD" | jq -r '.conversation_summary // .last_assistant_message // empty' 2>/dev/null || true)
    TRANSCRIPT_PATH=$(printf '%s' "$STDIN_PAYLOAD" | jq -r '.transcript_path // empty' 2>/dev/null || true)
    # Truncate summary to avoid huge episodes (last_assistant_message can be long)
    SUMMARY="${SUMMARY:0:2000}"
fi

# --- 1. Save session snapshot (ALWAYS, even when snoozed) ---
if [ -n "$SESSION_ID" ]; then
    SNAPSHOT="${SESSIONS_DIR}/${SESSION_ID}.json"
    jq -n \
        --arg sid "$SESSION_ID" \
        --arg summary "$SUMMARY" \
        --arg transcript "$TRANSCRIPT_PATH" \
        --arg cwd "$(pwd)" \
        --arg branch "$(git branch --show-current 2>/dev/null || echo none)" \
        --arg ts "$(date -Iseconds)" \
        '{session_id:$sid,summary:$summary,transcript:$transcript,cwd:$cwd,branch:$branch,timestamp:$ts}' \
        > "$SNAPSHOT" 2>/dev/null

    # Keep only last 20 sessions
    ls -t "$SESSIONS_DIR"/*.json 2>/dev/null | tail -n +21 | xargs rm -f 2>/dev/null
fi

# --- Snooze check (only skips pending items, NOT persistence above) ---
SNOOZE_FILE="${HOME}/.cache/stop-hook-snooze"
SNOOZE_TTL=1800
if [ -f "$SNOOZE_FILE" ]; then
    SNOOZE_TIME=$(cat "$SNOOZE_FILE" 2>/dev/null || echo 0)
    NOW=$(date +%s)
    if [ $(( NOW - SNOOZE_TIME )) -lt $SNOOZE_TTL ]; then
        exit 0
    fi
fi

# This stop already follows a stop-hook block: let it through, never loop.
[ "$STOP_HOOK_ACTIVE" = true ] && exit 0

# --- 2. Check pending items ---

# Uncommitted git changes — build detailed file list for smart commit
GIT_SECTION=""
if [ "$STOP_GIT_CHECK" != off ] && git rev-parse --is-inside-work-tree &>/dev/null; then
    DIRTY=$(git status --porcelain 2>/dev/null | head -40)
    if [ -n "$DIRTY" ]; then
        REPO_NAME=$(basename "$(git rev-parse --show-toplevel)")
        GIT_SECTION="GIT: uncommitted changes in ${REPO_NAME}
Files:
${DIRTY}
"
        # Add short diff stat for context
        DIFF_STAT=$(git diff --stat HEAD 2>/dev/null | tail -5 || true)
        if [ -n "$DIFF_STAT" ]; then
            GIT_SECTION+="Diff stat:
${DIFF_STAT}
"
        fi
        # Check for common gitignore candidates
        UNTRACKED=$(echo "$DIRTY" | awk '/^\?\?/ {print $2}')
        GITIGNORE_CANDIDATES=""
        for F in $UNTRACKED; do
            case "$F" in
                *.log|*.tmp|*.bak|*.swp|*.swo|*~|*.pyc|__pycache__/*|node_modules/*|.DS_Store|*.o|*.so|target/*|dist/*|build/*|.cache/*|*.env|*.env.*|.venv/*|venv/*)
                    GITIGNORE_CANDIDATES+="  $F"$'\n'
                    ;;
            esac
        done
        if [ -n "$GITIGNORE_CANDIDATES" ]; then
            GIT_SECTION+="Likely .gitignore candidates:
${GITIGNORE_CANDIDATES}"
        fi
    fi
fi

# Unmerged git worktrees
if command -v git &>/dev/null && git rev-parse --is-inside-work-tree &>/dev/null; then
    MAIN_REPO=$(git rev-parse --show-toplevel 2>/dev/null)
    # Main worktree = first entry of the list (the checkout holding the common git dir).
    PRIMARY_WT=$(git worktree list --porcelain 2>/dev/null | sed -n 's/^worktree //p' | head -1)
    if [ -n "$MAIN_REPO" ]; then
        while IFS= read -r WT_LINE; do
            WT_PATH=$(echo "$WT_LINE" | awk '{print $1}')
            WT_BRANCH=$(echo "$WT_LINE" | awk '{print $3}' | tr -d '[]')
            [ "$WT_PATH" = "$MAIN_REPO" ] && continue
            [[ "$WT_PATH" == *"/.git/"* ]] && continue
            [ "$WT_PATH" = "$PRIMARY_WT" ] && continue
            [ -z "$WT_BRANCH" ] && continue

            # Only worktrees this session created (its transcript holds the `git worktree add` for that
            # path). The one it runs in is skipped above. Others belong to someone else: never report.
            WT_REAL=$(cd "$WT_PATH" 2>/dev/null && pwd -P || echo "$WT_PATH")
            MINE=false
            if [ -n "$TRANSCRIPT_PATH" ] && [ -r "$TRANSCRIPT_PATH" ] \
                && grep -F "worktree add" "$TRANSCRIPT_PATH" 2>/dev/null | grep -qF -e "$WT_PATH" -e "$WT_REAL"; then
                MINE=true
            fi
            [ "$MINE" = true ] || continue

            MERGED=false
            for BASE in main dev; do
                if git rev-parse --verify "$BASE" &>/dev/null; then
                    if git merge-base --is-ancestor "$WT_BRANCH" "$BASE" 2>/dev/null; then
                        MERGED=true
                        break
                    fi
                fi
            done

            if [ "$MERGED" = true ]; then
                ITEMS+=("WORKTREE: $(basename "$WT_PATH") (branch $WT_BRANCH) is merged, can be removed")
            else
                ITEMS+=("WORKTREE: $(basename "$WT_PATH") (branch $WT_BRANCH) is NOT merged to main/dev")
            fi
        done < <(git worktree list 2>/dev/null)
    fi
fi

# --- Decision ---
HAS_ITEMS=false

# Build message with git section (smart commit) + other items (ask)
MSG=""

if [ -n "$GIT_SECTION" ]; then
    HAS_ITEMS=true
    MSG+="$GIT_SECTION"
fi

for ITEM in "${ITEMS[@]}"; do
    HAS_ITEMS=true
    MSG+="- $ITEM"$'\n'
done

if [ "$HAS_ITEMS" = false ]; then
    exit 0
fi

# Report a given pending state once per session: the same dirty files left on purpose
# must not block every following turn. A changed state is reported again.
if [ -n "$SESSION_ID" ]; then
    find "$SESSIONS_DIR" -name 'notified-*' -mtime +1 -delete 2>/dev/null || true
    NOTIFIED="${SESSIONS_DIR}/notified-${SESSION_ID}"
    STATE_HASH=$(printf '%s' "$MSG" | sha256sum | cut -d' ' -f1)
    [ "$(cat "$NOTIFIED" 2>/dev/null)" = "$STATE_HASH" ] && exit 0
    echo "$STATE_HASH" > "$NOTIFIED"
fi

if [ "$STOP_GIT_CHECK" = commit ]; then
    GIT_RULE="1. GIT FILES: analyze each file against the work you did this session:
   - Files YOU created or modified: stage and commit them (group by logical change, write a good commit message).
   - Files that are clearly .gitignore candidates (build artifacts, caches, logs, env files): add the pattern to .gitignore and commit that.
   - Files you did NOT touch and are unrelated to your work: ASK the user what to do with them (commit, ignore, discard?). Be brief.
   - If unsure whether a file is related: ASK. Don't guess."
else
    GIT_RULE="1. GIT FILES: do not commit anything on your own. Tell the user which files are uncommitted and ASK what to do (commit, ignore, discard?). Be brief."
fi

INSTRUCTIONS="SESSION CLOSE: pending items detected. Triage them.

${MSG}
RULES:
${GIT_RULE}
2. WORKTREE items: use AskUserQuestion to ask the user.
3. Do NOT write the snooze file yourself: this report fires once per pending state, the session can close after you handle it.
4. Then re-read your last message before this hook fired. If it was a question, re-present it. If it was a completion, the session can close."

printf '%s\n' "$INSTRUCTIONS" >&2
exit 2
