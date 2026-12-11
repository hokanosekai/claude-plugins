#!/usr/bin/env bash
# auto-format.sh must exit 0 when a formatter fails on the edited file (syntax error
# mid-edit). Before the fix the failing formatter status leaked out through set -e: exit 1 or
# 2 with no stderr (2 blocks the PostToolUse). Run: bash tests/auto-format-hook.sh
set -u
H="$(cd "$(dirname "$0")/../hooks" && pwd)"
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1 (expected '$2', got '$3')"; fail=1; fi; }

T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir "$T/bin"
# fake formatters so the test does not depend on what is installed
printf '#!/bin/sh\nexit 2\n' >"$T/bin/gofmt"; chmod +x "$T/bin/gofmt"
printf '#!/bin/sh\nexit 1\n' >"$T/bin/rustfmt"; chmod +x "$T/bin/rustfmt"
echo 'package x func (' >"$T/bad.go"; echo 'fn (' >"$T/bad.rs"

for f in bad.go bad.rs; do
  OUT=$(jq -nc --arg p "$T/$f" '{tool_name:"Edit",tool_input:{file_path:$p}}' | PATH="$T/bin:$PATH" "$H/auto-format.sh" 2>"$T/err"); rc=$?
  check "$f exit" 0 "$rc"
  check "$f stdout" '{}' "$OUT"
  check "$f stderr empty" "" "$(cat "$T/err")"
done
exit $fail
