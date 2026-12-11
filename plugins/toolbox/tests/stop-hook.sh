#!/usr/bin/env bash
# stop.sh must never exit 1 silently (set -e + pipefail + grep without match).
# Run: bash tests/stop-hook.sh
set -u
H="$(cd "$(dirname "$0")/../hooks" && pwd)"
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1 (expected '$2', got '$3')"; fail=1; fi; }

T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export HOME="$T/home"; mkdir -p "$HOME"
export CLAUDE_PLUGIN_DATA="$T/data"
export CLAUDE_PLUGIN_OPTION_STOP_GIT_CHECK=commit
R="$T/repo"; mkdir -p "$R"
git -C "$R" init -q -b main
git -C "$R" config user.email t@t; git -C "$R" config user.name t
echo a >"$R/tracked"; git -C "$R" add tracked; git -C "$R" commit -qm init

# run <session-id>: sets RC and ERR
run() {
  ERR=$(cd "$R" && jq -nc --arg s "$1" '{session_id:$s,stop_hook_active:false}' | "$H/stop.sh" 2>&1 >/dev/null); RC=$?
}
state() { # name, expected rc, stderr pattern ("" = empty)
  run "s-$1"
  check "$1 exit" "$2" "$RC"
  if [ -n "$3" ]; then
    case "$ERR" in *"$3"*) echo "ok   $1 stderr";; *) echo "FAIL $1 stderr lacks '$3'"; fail=1;; esac
  else
    check "$1 stderr empty" "" "$ERR"
  fi
}

state clean 0 ""

echo b >>"$R/tracked"
state modified-only 2 "tracked"
case "$ERR" in *"??"*) echo "FAIL modified-only lists untracked"; fail=1;; esac
git -C "$R" checkout -q tracked

echo x >"$R/new.txt"
state untracked-only 2 "?? new.txt"

echo b >>"$R/tracked"
echo y >"$R/debug.log"
state both 2 "gitignore candidates"
case "$ERR" in *"debug.log"*" M tracked"*|*" M tracked"*"debug.log"*) echo "ok   both lists both";; *) echo "FAIL both lacks files"; fail=1;; esac

# same state again in the same session: reported once, then let through
run "s-both"; check "both repeat exit" 0 "$RC"

# option off (default): dirty repo is ignored, even with a fresh session
for v in off ""; do
  if [ -z "$v" ]; then unset CLAUDE_PLUGIN_OPTION_STOP_GIT_CHECK; else export CLAUDE_PLUGIN_OPTION_STOP_GIT_CHECK=$v; fi
  run "s-off-${v:-unset}"; check "option ${v:-unset}: dirty repo exits 0" 0 "$RC"
  check "option ${v:-unset}: stderr empty" "" "$ERR"
done

# option ask: reports, but asks instead of committing
export CLAUDE_PLUGIN_OPTION_STOP_GIT_CHECK=ask
state ask 2 "ASK what to do"
case "$ERR" in *"stage and commit"*|*"Files YOU created"*) echo "FAIL ask tells Claude to commit"; fail=1;; *) echo "ok   ask does not commit";; esac

exit $fail
