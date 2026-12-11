#!/usr/bin/env bash
# validate-config.sh — Stop hook: validate CC config syntax before session close.
# Checks bash -n on shell hooks, jq . on JSON config files.
# Reports broken files, does NOT block close.

set -euo pipefail

BROKEN=()

# Validate shell hooks
for f in "${CLAUDE_CONFIG_DIR:-$HOME/.claude}"/hooks/*.sh; do
  [ -f "$f" ] || continue
  if ! bash -n "$f" 2>/dev/null; then
    BROKEN+=("$f (bash syntax)")
  fi
done

# Validate JSON config files (only symlinked ones = stow-managed)
for f in "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json"; do
  if [ -f "$f" ]; then
    if ! jq -e . "$f" > /dev/null 2>&1; then
      BROKEN+=("$f (invalid JSON)")
    fi
  fi
done

# stdout must be pure JSON: Codex rejects anything else on Stop.
if [ ${#BROKEN[@]} -gt 0 ]; then
  MSG="Broken config files:"
  for b in "${BROKEN[@]}"; do
    MSG+=$'\n'"  - $b"
  done
  MSG+=$'\n'"Fix before restarting CC."
  jq -n --arg msg "$MSG" '{systemMessage: $msg}'
else
  echo "{}"
fi
