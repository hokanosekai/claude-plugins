---
name: knowledge-fetch
description: what do I know about, check vault first, look up, do I have notes on, prefetch, check knowledge. Search qmd + vault before task. Found → inject. Gap → research + capture.
---

# Knowledge Fetch

## Overview

Universal knowledge lookup primitive. Before doing work, check what we already know. If gaps exist, research and capture.

## When to Use

- Before implementing a feature ("do I have notes on this pattern?")
- Before researching a topic ("what do I already know?")
- When a user asks about a domain covered by the vault

## Pattern

```
Request → knowledge-fetch → found? → inject context
                          → gap?   → research → vault-capture → re-embed
```

## Steps

### Step 1 — qmd semantic search

Query for relevant text chunks across vault collections:

```
qmd.query(searches=[{type:"vec", query:"<topic>"}], collection="${user_config.qmd_collection}", intent="...", limit=5)
```

This gives relevant markdown passages with BM25 + vector ranking.

**Without qmd:** if `capabilities.qmd` is false in `vault-profile.json` (or qmd is not installed), use `rg -il "<topic words>" "$VAULT"` then `core-vault.get_note` on the top hits. Gap detection is off: report what was found, do not infer absence.

### Step 2 — Assess coverage

- If strong results → inject as context, proceed with the task
- If partial results → note the gaps, proceed but flag for later
- If nothing relevant → move to Step 3

### Step 3 — Research + Capture (if gap detected)

1. Research via WebSearch (MCP) / WebFetch (builtin) / `npx ctx7@latest` (bash) for library docs
2. Capture findings via vault-capture skill
3. The PostToolUse hook auto-re-embeds new notes into qmd index — no manual step needed.

## What NOT to do

- Don't research before checking existing knowledge (wastes time + API calls)
- Don't force capture if the information isn't worth a vault note
