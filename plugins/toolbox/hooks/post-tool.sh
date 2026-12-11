#!/usr/bin/env bash
set -euo pipefail

# PostToolUse hook on Bash|Grep|WebFetch|Read: one updatedToolOutput per tool call.
# 1. Bash only: mask secrets in stdout/stderr (hooks/redact-secrets).
# 2. Compress through the RTK after_tool pipeline (`rtk hook claude`, RTK >= 1.2.1,
#    PostToolUse payload on stdin). RTK only ever receives the masked payload, so
#    its recall entry (sqlite) is masked too.
# Fallback: rtk absent, failing, timing out (2 s) or emitting nothing usable => the
# masked output goes out alone. Nothing is emitted when nothing changed.
# PostToolUse does not fire for failed commands (PostToolUseFailure, not covered).

INPUT=$(cat -)
TOOL=$(echo "$INPUT" | jq -r '.tool_name // empty')
case "$TOOL" in Bash | Grep | WebFetch | Read) ;; *) exit 0 ;; esac

MASKED=""
if [ "$TOOL" = "Bash" ]; then
	REDACTOR="$(dirname "${BASH_SOURCE[0]}")/redact-secrets"
	[ -x "$REDACTOR" ] || exit 0
	# Bash tool_response is an object {stdout, stderr, interrupted, isImage}
	[ "$(echo "$INPUT" | jq -r '.tool_response | type')" = "object" ] || exit 0
	[ "$(echo "$INPUT" | jq -r '.tool_response.isImage // false')" = "false" ] || exit 0

	# jq -j: no added newline; trailing x guards against $(...) stripping newlines
	ORIG_OUT=$(echo "$INPUT" | jq -j '.tool_response.stdout // ""'; printf x)
	ORIG_ERR=$(echo "$INPUT" | jq -j '.tool_response.stderr // ""'; printf x)
	OUT=$(printf %s "${ORIG_OUT%x}" | "$REDACTOR"; printf x)
	ERR=$(printf %s "${ORIG_ERR%x}" | "$REDACTOR"; printf x)
	if [ "$OUT" != "$ORIG_OUT" ] || [ "$ERR" != "$ORIG_ERR" ]; then
		OUT=${OUT%x}
		ERR=${ERR%x}
		MASKED=$(echo "$INPUT" | jq -c --rawfile o <(printf %s "$OUT") --rawfile e <(printf %s "$ERR") '.tool_response |= (.stdout = $o | .stderr = $e)')
		INPUT=$MASKED
	fi
fi

# Compression on the (masked) payload
if command -v rtk >/dev/null 2>&1; then
	if C=$(printf %s "$INPUT" | timeout 2 rtk hook claude 2>/dev/null) &&
		echo "$C" | jq -e '.hookSpecificOutput.updatedToolOutput != null' >/dev/null 2>&1; then
		echo "$C" | jq -c .
		exit 0
	fi
fi

# Masked output alone
[ -n "$MASKED" ] || exit 0
echo "$MASKED" | jq -c '{
    hookSpecificOutput: {
        hookEventName: "PostToolUse",
        updatedToolOutput: .tool_response
    }
}'
