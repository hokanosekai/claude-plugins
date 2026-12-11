#!/usr/bin/env bash
set -euo pipefail

# SessionStart hook: inject environment context for Claude.
# stdout is added as context to the conversation.
# Vault context lives in its own plugin.

DATA_DIR="${CLAUDE_PLUGIN_DATA:-$HOME/.cache/claude-toolbox}"
GHQ_ROOT="${CLAUDE_PLUGIN_OPTION_GHQ_ROOT:-$HOME/ghq}"
GHQ_ROOT="${GHQ_ROOT/#\~/$HOME}"
GHQ_ROOT="${GHQ_ROOT%/}"

# Stack detection (recursive, maxdepth 3)
detect_stack() {
    local repo="$1"
    if find "$repo" -maxdepth 3 -name "Cargo.toml" -print -quit 2>/dev/null | grep -q .; then
        echo "Rust"
    elif find "$repo" -maxdepth 3 -name "go.mod" -print -quit 2>/dev/null | grep -q .; then
        echo "Go"
    elif find "$repo" -maxdepth 3 -name "package.json" -print -quit 2>/dev/null | grep -q .; then
        if find "$repo" -maxdepth 3 -name "tsconfig.json" -print -quit 2>/dev/null | grep -q .; then
            echo "TypeScript"
        else
            echo "Node.js"
        fi
    elif find "$repo" -maxdepth 3 \( -name "requirements.txt" -o -name "pyproject.toml" \) -print -quit 2>/dev/null | grep -q .; then
        echo "Python"
    elif find "$repo" -maxdepth 3 -name "Makefile" -print -quit 2>/dev/null | grep -q .; then
        echo "C/Make"
    else
        echo "unknown"
    fi
}

LINES=()

# --- Domain override (one-shot) ---
OVERRIDE_FILE="${DATA_DIR}/domain-override"
# Legacy location still written by older /context helpers; honoured once, then removed.
LEGACY_OVERRIDE_FILE="${HOME}/.cache/claude-context/domain-override"
[ -f "$OVERRIDE_FILE" ] || { [ -f "$LEGACY_OVERRIDE_FILE" ] && OVERRIDE_FILE="$LEGACY_OVERRIDE_FILE"; }
DOMAIN_OVERRIDE=""
if [ -f "$OVERRIDE_FILE" ]; then
    DOMAIN_OVERRIDE=$(cat "$OVERRIDE_FILE")
    rm -f "$OVERRIDE_FILE"
fi
mkdir -p "$DATA_DIR"

# --- Time ---
HOUR=$(date +%H)
if [ "$HOUR" -lt 6 ]; then
    TIME_CTX="Night ($(date +%H:%M))"
elif [ "$HOUR" -lt 12 ]; then
    TIME_CTX="Morning ($(date +%H:%M))"
elif [ "$HOUR" -lt 18 ]; then
    TIME_CTX="Afternoon ($(date +%H:%M))"
else
    TIME_CTX="Evening ($(date +%H:%M))"
fi
LINES+=("Time: $TIME_CTX")

# --- Git ---
if git rev-parse --is-inside-work-tree &>/dev/null; then
    BRANCH=$(git branch --show-current 2>/dev/null || echo "detached")
    REPO=$(basename "$(git rev-parse --show-toplevel 2>/dev/null)" 2>/dev/null || echo "unknown")
    LINES+=("Git: $BRANCH @ $REPO")
fi

# --- Domain detection (project:<name> for checkouts under the ghq root) ---
DOMAIN="unknown"
STACK=""
BRANCH=""
REPO_PATH=""
if [ -n "$DOMAIN_OVERRIDE" ]; then
    DOMAIN="$DOMAIN_OVERRIDE"
    # Still detect stack/branch for project domains: <root>/<host>/<owner>/<name>
    case "$DOMAIN" in
        project:*)
            for CAND in "$GHQ_ROOT"/*/*/"${DOMAIN#project:}"; do
                if [ -d "$CAND" ]; then
                    REPO_PATH="$CAND"
                    break
                fi
            done
            ;;
    esac
else
    case "$PWD/" in
        "$GHQ_ROOT"/*/*/*/*)
            REL="${PWD#"$GHQ_ROOT"/}"            # host/owner/repo/...
            IFS=/ read -r HOST OWNER REPO_NAME _ <<<"$REL"
            DOMAIN="project:${REPO_NAME}"
            REPO_PATH="$GHQ_ROOT/$HOST/$OWNER/$REPO_NAME"
            ;;
    esac
fi
if [ -n "$REPO_PATH" ] && [ -d "$REPO_PATH" ]; then
    STACK=$(detect_stack "$REPO_PATH")
    BRANCH=$(cd "$REPO_PATH" && git branch --show-current 2>/dev/null || echo "unknown")
fi

# Unknown domain: say nothing, another plugin (vault) may own this cwd.
[ "$DOMAIN" != "unknown" ] && LINES+=("Domain: $DOMAIN")
if [ -n "$STACK" ] && [ "$STACK" != "unknown" ]; then
    LINES+=("Domain stack: $STACK")
fi
if [ -n "$BRANCH" ] && [ "$BRANCH" != "unknown" ]; then
    LINES+=("Domain branch: $BRANCH")
fi

# --- Tools ---
TOOLS=()
command -v rtk &>/dev/null && TOOLS+=("rtk")
command -v jq &>/dev/null && TOOLS+=("jq")
command -v shfmt &>/dev/null && TOOLS+=("shfmt")
command -v prettier &>/dev/null && TOOLS+=("prettier")
command -v ruff &>/dev/null && TOOLS+=("ruff")
if [ ${#TOOLS[@]} -gt 0 ]; then
    LINES+=("Tools: $(IFS=', '; echo "${TOOLS[*]}")")
fi

# --- Output ---
echo "Session context:"
for LINE in "${LINES[@]}"; do
    echo "- $LINE"
done
