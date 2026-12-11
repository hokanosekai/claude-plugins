#!/usr/bin/env bash
# Tests for the worktree section of hooks/stop.sh. Run: bash tests/stop-worktrees.test.sh
# Repos are built in a tempdir; HOME and CLAUDE_PLUGIN_DATA are isolated (snooze, dedup state).
set -u
H="$(cd "$(dirname "$0")/../hooks" && pwd)"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
T=$(cd "$T" && pwd -P)
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1 (expected '$2', got '$3')"; fail=1; fi; }

export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@t GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@t
R="$T/repo"
git init -q -b main "$R"
git -C "$R" commit -q --allow-empty -m init
git -C "$R" worktree add -q -b foreign "$T/foreign"          # created by someone else, merged
git -C "$R" worktree add -q -b mine "$T/mine"                # created by this session
git -C "$T/mine" commit -q --allow-empty -m work             # left unmerged
git -C "$R" worktree add -q -b mine-merged "$T/mine-merged"  # created by this session, merged
git -C "$R" worktree add -q -b foreign-ahead "$T/foreign-ahead"
git -C "$T/foreign-ahead" commit -q --allow-empty -m other

TR="$T/transcript.jsonl"
jq -nc --arg c "git worktree add -b mine $T/mine" '{tool_input:{command:$c}}' >"$TR"
jq -nc --arg c "git worktree add -b mine-merged $T/mine-merged" '{tool_input:{command:$c}}' >>"$TR"
jq -nc --arg c "ls $T/foreign $T/foreign-ahead" '{tool_input:{command:$c}}' >>"$TR"

# run SESSION_ID TRANSCRIPT CWD -> stderr in $T/err, prints exit code
run() {
  jq -nc --arg s "$1" --arg t "$2" '{session_id:$s,transcript_path:$t}' \
    | (cd "$3" && env HOME="$T/home" CLAUDE_PLUGIN_DATA="$T/data" "$H/stop.sh" 2>"$T/err" >/dev/null)
  echo $?
}
mkdir -p "$T/home"
reset() { rm -rf "$T/data" "$T/home/.cache"; }

reset; code=$(run s1 "$TR" "$R")
check "session creator: exit 2" 2 "$code"
check "created+unmerged reported" 1 "$(grep -c 'WORKTREE: mine (branch mine) is NOT merged' "$T/err")"
check "created+merged reported" 1 "$(grep -c 'WORKTREE: mine-merged (branch mine-merged) is merged' "$T/err")"
check "foreign worktree not reported" 0 "$(grep -c 'foreign' "$T/err")"
check "main worktree not reported" 0 "$(grep -c 'WORKTREE: repo' "$T/err")"

reset; code=$(run s2 "$T/none.jsonl" "$R")
check "no transcript: nothing reported, exit 0" "0" "$code"

# only foreign worktrees left
git -C "$R" worktree remove --force "$T/mine"; git -C "$R" worktree remove --force "$T/mine-merged"
reset; code=$(run s3 "$TR" "$R")
check "only foreign worktrees: exit 0" 0 "$code"

# run from inside a linked worktree: main worktree is never listed
reset; code=$(run s4 "$TR" "$T/foreign")
check "cwd in linked worktree: exit 0, main not reported" 0 "$code"

# dedup: same state not reported twice
git -C "$R" worktree add -q -b again "$T/again"
jq -nc --arg c "git worktree add -b again $T/again" '{tool_input:{command:$c}}' >>"$TR"
reset; run s5 "$TR" "$R" >/dev/null; code=$(run s5 "$TR" "$R")
check "same state twice: second silent" 0 "$code"

# snooze
reset; mkdir -p "$T/home/.cache"; date +%s >"$T/home/.cache/stop-hook-snooze"
code=$(run s6 "$TR" "$R"); check "snoozed: exit 0" 0 "$code"

# stop_git_check option: worktrees are always reported, the dirty-repo section only when on
git -C "$R" worktree remove --force "$T/again" 2>/dev/null
git -C "$R" worktree add -q -b again2 "$T/again2"
jq -nc --arg c "git worktree add -b again2 $T/again2" '{tool_input:{command:$c}}' >>"$TR"
echo dirty >"$R/dirty.txt"
reset; code=$(run s7 "$TR" "$R")
check "option unset: worktree reported" 1 "$(grep -c "WORKTREE: again2" "$T/err")"
check "option unset: no git section" 0 "$(grep -c "GIT: uncommitted" "$T/err")"
export CLAUDE_PLUGIN_OPTION_STOP_GIT_CHECK=ask
reset; code=$(run s8 "$TR" "$R")
check "option ask: git section reported" 1 "$(grep -c "GIT: uncommitted" "$T/err")"
unset CLAUDE_PLUGIN_OPTION_STOP_GIT_CHECK

exit $fail
