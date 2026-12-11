#!/usr/bin/env bash
# Fake-input tests for the auto mode behavior of the Bash hooks. Run: bash tests/auto-mode-hooks.sh
set -u
H="$(cd "$(dirname "$0")/../hooks" && pwd)"
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1 (expected '$2', got '$3')"; fail=1; fi; }

pre() { jq -nc --arg m "$1" --arg c "$2" '{tool_name:"Bash",permission_mode:$m,tool_input:{command:$c}}'; }
has_updated() { jq -e '.hookSpecificOutput.updatedInput' >/dev/null 2>&1 && echo yes || echo no; }

for mode in auto default acceptEdits; do
  want=yes; [ "$mode" = auto ] && want=no
  check "redact-pre $mode" "$want" "$(pre "$mode" 'echo hi' | "$H/redact-bash-output.sh" | has_updated)"
done
check "redact-pre no mode (unchanged)" yes "$(jq -nc '{tool_name:"Bash",tool_input:{command:"echo hi"}}' | "$H/redact-bash-output.sh" | has_updated)"

# rtk: fake binary so the test does not depend on rtk being installed
FAKE=$(mktemp -d); trap 'rm -rf "$FAKE"' EXIT
printf '#!/bin/sh\n[ "$1" = "--version" ] && { echo "rtk 0.30.0"; exit 0; }\necho "rtk $2"\n' >"$FAKE/rtk"; chmod +x "$FAKE/rtk"
# Auto mode refuses the other calls of a response that groups a rewritten Bash, so no rewrite in auto
for mode in auto default; do
  want=yes; [ "$mode" = auto ] && want=no
  check "rtk $mode" "$want" "$(pre "$mode" 'git status' | PATH="$FAKE:$PATH" "$H/rtk-rewrite.sh" | has_updated)"
done

# post-side redaction (former redact-bash-post cases) lives in tests/post-tool-hook.sh
exit $fail
