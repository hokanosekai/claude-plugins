#!/usr/bin/env bash
# Shared setup, sourced by every vault hook. Exits the hook silently when no vault is configured.

VAULT_PATH="${CLAUDE_PLUGIN_OPTION_VAULT_PATH:-${VAULT_PATH:-}}"
# Other runtimes (Codex) pass no plugin options: reuse the Claude Code plugin config.
CC_SETTINGS="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/settings.json"
if [ -z "$VAULT_PATH" ] && [ -f "$CC_SETTINGS" ]; then
    VAULT_PATH=$(jq -r '.pluginConfigs["vault@hokanosekai"].options.vault_path // empty' "$CC_SETTINGS" 2>/dev/null || true)
fi
[ -n "$VAULT_PATH" ] || exit 0
VAULT_PATH="${VAULT_PATH%/}"

QMD_COLLECTION="${CLAUDE_PLUGIN_OPTION_QMD_COLLECTION:-vault}"
DAILY_LOG="${CLAUDE_PLUGIN_OPTION_DAILY_LOG:-true}"
STATE_DIR="${CLAUDE_PLUGIN_DATA:-}"
if [ -z "$STATE_DIR" ]; then
    # Share the vault profile written by /vault-init under Claude Code when it exists.
    STATE_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/plugins/data/vault-hokanosekai"
    [ -d "$STATE_DIR" ] || STATE_DIR="$HOME/.local/state/claude-vault"
fi
mkdir -p "$STATE_DIR"

has_qmd() {
    command -v qmd >/dev/null 2>&1
}

# profile_get <jq-filter> <default>: read a value from the vault profile written by /vault-init.
# Prints the default when the profile is missing, unreadable, or the value is null/empty.
profile_get() {
    local file="$STATE_DIR/vault-profile.json" value
    if [ -f "$file" ] && value=$(jq -r "$1" "$file" 2>/dev/null) && [ -n "$value" ] && [ "$value" != "null" ]; then
        printf '%s' "$value"
    else
        printf '%s' "$2"
    fi
}

export VAULT_PATH QMD_COLLECTION DAILY_LOG STATE_DIR

# Vault layout, from the profile written by /vault-init (defaults match the preset layout).
INBOX_DIR=$(profile_get '.folders.inbox' "inbox")
JOURNAL_DIR=$(profile_get '.folders.journal' "journal")
DAILY_PATTERN=$(profile_get '.journal.daily' "YYYY-MM-DD.md")
# Pending tag: the "pending*" value seen under the status prefix in the vault, else status/pending-review.
PENDING_TAG=$(profile_get '(.prefixVocab.status // []) | map(select(test("^pending"))) | first // empty | "status/" + .' "status/pending-review")

# daily_note_path <YYYY-MM-DD>: print the path of the daily note of a date, if it exists.
# Looks in the journal folder (depth <= 2, so a daily/ subfolder works) for the filename family of
# the profile pattern: YYYY-MM-DD..., or YYYYMMDD...
daily_note_path() {
    local day="$1" stamp="$1"
    case "$DAILY_PATTERN" in YYYYMMDD*) stamp="${day//-/}" ;; esac
    [ -d "$VAULT_PATH/$JOURNAL_DIR" ] || return 0
    find "$VAULT_PATH/$JOURNAL_DIR" -maxdepth 2 -type f -name "$stamp*.md" 2>/dev/null | sort | head -1
}

export INBOX_DIR JOURNAL_DIR DAILY_PATTERN PENDING_TAG
