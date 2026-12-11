---
name: vault-health
description: audit vault, health check, vault quality, check vault, vault stats, broken links. Find broken wikilinks, missing frontmatter, orphans, stale inbox, tag issues. Report with fix actions.
---

# Vault Health

## Overview

Diagnose vault quality issues. Produce a report with concrete actions.

## When to Use

- User says "audit", "health check", "vault health"
- Part of the weekly-review flow
- After a large batch of captures or imports

## Checks

### 1. Overall stats

```
core-vault.get_stats()
```

Returns `{ total, byType, byTag, inboxCount, orphanCount, brokenLinkCount }` — a single call gives the full picture.

### 2. Broken links

```
core-vault.find_broken_links()
```

Returns `[{ file, line, target }]` — every wikilink pointing to a non-existent note.

### 3. Stale inbox

```
core-vault.get_stale_inbox({ days: 7 })
```

Returns `[{ path, title, created, age }]` — notes in `inbox/` older than 7 days needing triage.

### 4. Missing frontmatter

```
core-vault.get_stats()           → check byType for "unknown" entries
core-vault.find_by_type({ type: "unknown" })  → list them
```

Notes without a valid `type:` field show up as `"unknown"` in byType stats.

### 5. Tag issues

Review `get_stats()` byTag output — look for single-use tags, uppercase, spaces, deprecated `type/` prefix tags.

### 6. Project index gaps

```
core-vault.find_by_type({ type: "project" })
```

Cross-reference the returned list with `projects/` folders on disk (via Glob tool). Any folder without an `index.md` is a gap.

Note: Glob is CWD-relative. If the vault is not under the current working directory, use absolute path: `Glob pattern="**/index.md" path="${user_config.vault_path}/projects/"`.

### 7. Orphan notes

Covered by `get_stats().orphanCount`. For details, cross-reference files with zero incoming links against entry points (hub files, index files, templates, dailies).

## Output Format

```markdown
## Vault Health Report — YYYY-MM-DD

### Critical
- [ ] X broken wikilinks (from `find_broken_links`)
- [ ] X inbox notes > 7 days (from `get_stale_inbox`)
- [ ] X notes without valid type (from `find_by_type`)

### Warnings
- [ ] X orphan notes (from `get_stats`)
- [ ] X single-use tags (from `get_stats` byTag analysis)

### Stats (from `get_stats`)
- Total notes: N
- By type: [list from byType]
- Inbox: N pending
```

Present the report, then ask user which items to fix. Don't auto-fix without validation.
