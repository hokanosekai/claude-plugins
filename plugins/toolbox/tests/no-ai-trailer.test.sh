#!/usr/bin/env bash
# Fake-input tests for hooks/no-ai-trailer.sh. Run: bash tests/no-ai-trailer.test.sh
set -u
H="$(cd "$(dirname "$0")/../hooks" && pwd)"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export CLAUDE_PLUGIN_OPTION_BLOCK_AI_TRAILER=true
fail=0; ok=0; ko=0
check() { if [ "$2" = "$3" ]; then echo "ok   $1"; ok=$((ok + 1)); else echo "FAIL $1 (expected '$2', got '$3')"; ko=$((ko + 1)); fail=1; fi; }

# run MODE CWD COMMAND -> prints deny|pass, sets LAST to raw output
run() {
  LAST=$(jq -nc --arg m "$1" --arg d "$2" --arg c "$3" '{tool_name:"Bash",permission_mode:$m,cwd:$d,tool_input:{command:$c}}' | "$H/no-ai-trailer.sh")
  [ "$(jq -r '.hookSpecificOutput.permissionDecision // empty' <<<"$LAST" 2>/dev/null)" = deny ] && echo deny || echo pass
}
t() { check "$1" "$2" "$(run default "$T" "$3")"; }

SESS='Claude-Session: https://claude.ai/code/session_abc'
COA='Co-authored-by: Claude <noreply@anthropic.com>'

t "normal -m passes" pass 'git commit -m "feat: add thing"'
t "-m with session trailer" deny "git commit -m \"feat: x

$SESS\""
t "session link only" deny 'git commit -m "x https://claude.ai/code/session_1"'
t "second -m with co-author" deny "git commit -m 'feat: x' -m '$COA'"
t "co-author case-insensitive" deny "git commit -m 'x' -m 'CO-AUTHORED-BY: claude'"
t "co-author other bot with anthropic" deny "git commit -m 'x' -m 'Co-Authored-By: Bot <a@anthropic.com>'"
t "human co-author passes" pass "git commit -m 'x' -m 'Co-authored-by: Jane <j@example.com>'"
t "generated with" deny 'git commit -m "x Generated with [Claude Code](https://claude.com/claude-code)"'
t "attached -m" deny "git commit -m\"x $SESS\""
t "-am cluster" deny "git commit -am \"x $SESS\""
t "--message=" deny "git commit --message=\"x $SESS\""
t "heredoc in -m" deny "git commit -m \"\$(cat <<'EOF'
feat: x

$SESS
EOF
)\""
t "heredoc in -m clean" pass "git commit -m \"\$(cat <<'EOF'
feat: x don't
EOF
)\""
t "-F - heredoc" deny "git commit -F - <<'EOF'
feat: x

$SESS
EOF"
t "-F - heredoc clean" pass "git commit -F - <<EOF
feat: x
EOF"
printf 'feat: x\n\n%s\n' "$SESS" >"$T/bad.txt"; printf 'feat: x\n' >"$T/good.txt"
t "-F file with trailer" deny "git commit -F $T/bad.txt"
t "-F clean file" pass "git commit -F $T/good.txt"
t "--file= trailer" deny "git commit --file=$T/bad.txt"
t "-F relative to cwd" deny "git commit -F bad.txt"
t "-F missing file passes" pass "git commit -F $T/nope.txt"
t "--amend with trailer" deny "git commit --amend -m \"x $SESS\""
t "--amend no message passes" pass "git commit --amend --no-edit"
t "rtk git commit" deny "rtk git commit -m \"x $SESS\""
t "compound cd && commit" deny "cd /x && git add -A && git commit -m \"x $SESS\""
t "git -C dir commit" deny "git -C /x commit -m \"x $SESS\""
t "git -c k=v commit" deny "git -c user.name=a commit -m \"x $SESS\""
t "env prefix" deny "GIT_AUTHOR_NAME=a git commit -m \"x $SESS\""
t "gh pr create --body session link" deny "gh pr create --title t --body \"x https://claude.ai/code/session_1\""
t "gh pr create --body clean" pass 'gh pr create --title t --body "fix the thing"'
t "gh pr edit --body-file bad" deny "gh pr edit 3 --body-file $T/bad.txt"
t "gh pr edit --body-file clean" pass "gh pr edit 3 --body-file $T/good.txt"
t "gh pr create --body-file - heredoc" deny "gh pr create --body-file - <<'EOF'
$SESS
EOF"
t "gh pr view passes" pass "gh pr view 3 --comments # $SESS"
t "grep pattern, no commit" pass 'grep Claude-Session x'
t "echo pattern alone" pass "echo '$SESS'"
t "clean commit + grep for pattern elsewhere" pass "git commit -m 'feat: x' && grep -r 'Claude-Session:' ."
t "clean commit + heredoc with pattern for other cmd" pass "git commit -m 'x' && cat <<'EOF' > notes.txt
$SESS
EOF"
t "git log grep passes" pass "git log --grep='Claude-Session:' --oneline"
t "empty command passes" pass ''

# auto mode: same deny, no updatedInput
run auto "$T" "git commit -m \"x $SESS\"" >/dev/null
check "auto mode denies" deny "$(run auto "$T" "git commit -m \"x $SESS\"")"
check "auto mode no updatedInput" no "$(jq -e '.. | .updatedInput? // empty' <<<"$LAST" >/dev/null 2>&1 && echo yes || echo no)"
run auto "$T" 'git commit -m "ok"' >/dev/null
check "auto mode clean: no output" "" "$LAST"
run default "$T" "git commit -m '$SESS'" >/dev/null
check "deny reason says what to remove" yes "$(jq -r '.hookSpecificOutput.permissionDecisionReason' <<<"$LAST" | grep -q Remove && echo yes || echo no)"

# option off or unset: the hook never denies
check "option false: allows" pass "$(CLAUDE_PLUGIN_OPTION_BLOCK_AI_TRAILER=false run default "$T" "git commit -m \"x $SESS\"")"
check "option unset: allows" pass "$(unset CLAUDE_PLUGIN_OPTION_BLOCK_AI_TRAILER; run default "$T" "git commit -m \"x $SESS\"")"

echo "ok=$ok ko=$ko"
exit $fail
