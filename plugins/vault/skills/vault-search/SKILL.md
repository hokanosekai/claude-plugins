---
name: vault-search
description: find, search, where is, locate, look for, what do I have on. Search vault — guides method: qmd (content), core-vault (tags/type/backlinks), hub (aggregated).
---

# Vault Search

## Overview

Multiple search methods exist. Choose the right one for the query type.

## When to Use

- User asks "find", "search", "where is", "what do I have on"
- Need to locate a note before creating (dedup check)
- Looking for notes by tag, type, content, or relationship

## Method Selection

| Query type | Method | Example |
|-----------|--------|---------|
| Semantic/keyword in content | `qmd.query` (MCP) | `qmd.query(searches=[{type:"vec", query:"..."}], collection="${user_config.qmd_collection}")` |
| Semantic/keyword, no qmd | `rg -il "<words>" "$VAULT"` + `core-vault.find_by_tag/find_by_type/list_notes` | If `capabilities.qmd` is false in `vault-profile.json` (or qmd is not installed), use this row instead of `qmd.query`. |
| By tag | `core-vault.find_by_tag` (MCP) | `find_by_tag({ tag: "status/active" })` |
| By type | `core-vault.find_by_type` (MCP) | `find_by_type({ type: "project" })` |
| By backlinks | `core-vault.get_backlinks` (MCP) | `get_backlinks({ note: "path/to/note.md" })` |
| Frontmatter field | `core-vault.get_frontmatter` (MCP) | `get_frontmatter({ path: "..." })` |
| Exact filename | Glob tool | `**/capture-*.md` |
| Aggregated view | Hub notes | Read the hub folder named by `folders.hub` in `vault-profile.json` (skip when null), e.g. `<folders.hub>/<hub-note>.md` |

## Combining Methods

For complex queries, chain methods:

1. Tag search to narrow scope → then text search within results
2. Type filter → then backlinks for relationships
3. Hub dataview for overview → then direct read for details

For deep questions ("what do I know about X?"):
1. `qmd.query` for semantic search → gives relevant passages
2. `core-vault.find_by_tag` + `find_by_type` to narrow scope
3. `core-vault.get_note` to read full content
