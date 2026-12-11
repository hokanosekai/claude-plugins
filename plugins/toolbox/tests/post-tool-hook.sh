#!/usr/bin/env bash
# Fake-input tests for hooks/post-tool.sh (mask then compress). Run: bash tests/post-tool-hook.sh
set -u
H="$(cd "$(dirname "$0")/../hooks" && pwd)"
fail=0
check() { if [ "$2" = "$3" ]; then echo "ok   $1"; else echo "FAIL $1 (expected '$2', got '$3')"; fail=1; fi; }

T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
FAKE="$T/fake"; NONE="$T/none"; mkdir -p "$FAKE" "$NONE"
# Fake rtk: `rtk hook claude` records its stdin (stands for the recall entry), compresses
# any Bash stdout / Grep content / WebFetch result over 500 chars, ignores Read (json-reads off).
cat >"$FAKE/rtk" <<'SH'
#!/bin/sh
[ "$1 $2" = "hook claude" ] || exit 2
IN=$(cat); printf %s "$IN" >"$RTK_SEEN"
printf '%s\n' "$IN" | jq -c '
  {Bash:"stdout", Grep:"content", WebFetch:"result"}[.tool_name] as $k
  | if $k == null or ((.tool_response[$k] // "") | length) <= 500 then empty
    else {hookSpecificOutput:{hookEventName:"PostToolUse",updatedToolOutput:(.tool_response | .[$k] = "COMPRESSED")}} end'
SH
chmod +x "$FAKE/rtk"
export RTK_SEEN="$T/seen"
# PATH with the hook deps but without rtk
for b in jq perl timeout bash env cat dirname printf; do p=$(command -v "$b") && ln -sf "$p" "$NONE/$b"; done

TOKEN="ghp_$(printf 'a%.0s' $(seq 40))"
LONG=$(for i in $(seq 1 300); do echo "src/file$i.c:$i: match line $i"; done)
bash_in() { jq -nc --arg o "$1" --arg e "$2" --arg m "${3:-default}" '{hook_event_name:"PostToolUse",tool_name:"Bash",permission_mode:$m,tool_input:{command:"x"},tool_response:{stdout:$o,stderr:$e,interrupted:false,isImage:false}}'; }
run() { PATH="$FAKE:$PATH" "$H/post-tool.sh"; }
out() { jq -r '.hookSpecificOutput.updatedToolOutput.'"$1"; }

# secret in a long Bash output: final output and recall entry masked
: >"$RTK_SEEN"
R=$(bash_in "token $TOKEN
$LONG" "" | run)
check "long+secret emits event" PostToolUse "$(echo "$R" | jq -r '.hookSpecificOutput.hookEventName')"
check "long+secret compressed" COMPRESSED "$(echo "$R" | out stdout)"
check "long+secret final output masked" 0 "$(echo "$R" | grep -c "$TOKEN")"
check "long+secret rtk got payload" 1 "$(grep -c PostToolUse "$RTK_SEEN")"
check "long+secret recall masked" 0 "$(grep -c "$TOKEN" "$RTK_SEEN")"
check "long+secret keeps interrupted/isImage" "false false" "$(echo "$R" | jq -r '.hookSpecificOutput.updatedToolOutput | "\(.interrupted) \(.isImage)"')"

# the former redact-bash-post cases
R=$(bash_in "token $TOKEN
line2" "err $TOKEN" auto | run)
check "post emits event" PostToolUse "$(echo "$R" | jq -r '.hookSpecificOutput.hookEventName')"
check "post stdout redacted" 0 "$(echo "$R" | out stdout | grep -c "$TOKEN")"
check "post stderr redacted" 0 "$(echo "$R" | out stderr | grep -c "$TOKEN")"
check "post keeps other lines" line2 "$(echo "$R" | out stdout | tail -1)"
check "post keeps interrupted/isImage" "false false" "$(echo "$R" | jq -r '.hookSpecificOutput.updatedToolOutput | "\(.interrupted) \(.isImage)"')"
check "post clean output: no output" "" "$(bash_in hello "" | run)"
check "post unmatched tool: no output" "" "$(jq -nc '{tool_name:"Edit",tool_response:{}}' | run)"
check "post string response: no output" "" "$(jq -nc '{tool_name:"Bash",tool_response:"x"}' | run)"
check "post image: no output" "" "$(jq -nc --arg t "$TOKEN" '{tool_name:"Bash",tool_response:{stdout:$t,stderr:"",interrupted:false,isImage:true}}' | run)"

# short output unchanged
check "short output unchanged" "" "$(bash_in "$(echo ok)" "" | run)"

# Grep and WebFetch compressed
G=$(jq -nc --arg c "$LONG" '{tool_name:"Grep",tool_input:{pattern:"match"},tool_response:{mode:"content",numFiles:300,filenames:[],content:$c}}')
R=$(echo "$G" | run)
check "grep compressed" COMPRESSED "$(echo "$R" | out content)"
check "grep keeps response shape" "content,filenames,mode,numFiles" "$(echo "$R" | jq -r '.hookSpecificOutput.updatedToolOutput | keys | join(",")')"
W=$(jq -nc --arg c "$LONG" '{tool_name:"WebFetch",tool_input:{url:"https://x"},tool_response:{bytes:1,code:200,result:$c}}')
check "webfetch compressed" COMPRESSED "$(echo "$W" | run | out result)"

# Read of a JSON file unchanged
RJ=$(jq -nc --arg c "$(printf '{"a":1}\n%.0s' $(seq 1 100))" '{tool_name:"Read",tool_input:{file_path:"/x.json"},tool_response:{type:"text",file:{filePath:"/x.json",content:$c}}}')
check "read json unchanged" "" "$(echo "$RJ" | run)"

# rtk absent: masked output alone; clean output: nothing
R=$(bash_in "token $TOKEN
$LONG" "" | PATH="$NONE" "$H/post-tool.sh")
check "no rtk: masked" 0 "$(echo "$R" | grep -c "$TOKEN")"
check "no rtk: not compressed" 301 "$(echo "$R" | out stdout | wc -l | tr -d ' ')"
check "no rtk: clean long output: no output" "" "$(bash_in "$LONG" "" | PATH="$NONE" "$H/post-tool.sh")"

# rtk crashing / emitting garbage: masked output alone
BAD="$T/bad"; mkdir -p "$BAD"; printf '#!/bin/sh\ncat >/dev/null; echo oops; exit 1\n' >"$BAD/rtk"; chmod +x "$BAD/rtk"
R=$(bash_in "token $TOKEN" "" | PATH="$BAD:$PATH" "$H/post-tool.sh")
check "rtk crash: masked alone" "token [REDACTED]" "$(echo "$R" | out stdout | sed 's/\[REDACTED[^]]*\]/[REDACTED]/')"
check "rtk crash: clean output: no output" "" "$(bash_in "$LONG" "" | PATH="$BAD:$PATH" "$H/post-tool.sh")"

# rtk hanging: falls back within the timeout
SLOW="$T/slow"; mkdir -p "$SLOW"; printf '#!/bin/sh\nsleep 10\n' >"$SLOW/rtk"; chmod +x "$SLOW/rtk"
S=$(date +%s)
R=$(bash_in "token $TOKEN" "" | PATH="$SLOW:$PATH" "$H/post-tool.sh")
check "rtk timeout: masked alone" 0 "$(echo "$R" | grep -c "$TOKEN")"
check "rtk timeout: bounded" yes "$([ $(($(date +%s) - S)) -lt 6 ] && echo yes || echo no)"

# auto mode: PostToolUse does not touch the input, the hook still emits
R=$(bash_in "token $TOKEN
$LONG" "" auto | run)
check "auto mode emits compressed" COMPRESSED "$(echo "$R" | out stdout)"
check "auto mode never emits updatedInput" no "$(echo "$R" | jq -e '.hookSpecificOutput.updatedInput' >/dev/null 2>&1 && echo yes || echo no)"

# real rtk (throwaway HOME, posthook pipeline), when installed
if command -v rtk >/dev/null 2>&1 && rtk hook --help 2>&1 | grep -q claude; then
	export HOME="$T/home" XDG_CONFIG_HOME="$T/home/.config" XDG_DATA_HOME="$T/home/.local/share"
	mkdir -p "$XDG_CONFIG_HOME/rtk"
	printf 'schema_version = 1\n[pipeline]\nname = "t"\nextends = "rtk:posthook"\n' >"$XDG_CONFIG_HOME/rtk/pipeline.toml"
	{ echo "token $TOKEN"; for i in $(seq 1 5000); do echo "2026-01-01 INFO worker $i processed item $i ok"; done; } >"$T/big.txt"
	R=$(jq -nc --rawfile s "$T/big.txt" '{hook_event_name:"PostToolUse",tool_name:"Bash",tool_input:{command:"x"},tool_response:{stdout:$s,stderr:"",interrupted:false,isImage:false}}' | "$H/post-tool.sh")
	check "real rtk: compressed" yes "$([ "$(echo "$R" | out stdout | wc -l)" -lt 1000 ] && echo yes || echo no)"
	check "real rtk: output masked" 0 "$(echo "$R" | grep -c "$TOKEN")"
	HASH=$(echo "$R" | out stdout | grep -o 'rtk recall [0-9a-f]*' | tail -1 | awk '{print $3}')
	check "real rtk: recall hash present" yes "$([ -n "$HASH" ] && echo yes || echo no)"
	check "real rtk: recall masked" 0 "$(rtk recall "$HASH" --full 2>/dev/null | grep -c "$TOKEN")"
else
	echo "skip real rtk tests (rtk >= 1.2.1 not installed)"
fi
exit $fail
