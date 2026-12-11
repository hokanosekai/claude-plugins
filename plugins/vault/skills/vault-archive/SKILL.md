---
name: vault-archive
description: archive, clean up, this is done, remove note, archive note. Move note to archive/ preserving path. Fix incoming wikilinks. Tag status/archived.
---

# Vault Archive

## Overview

Move completed or obsolete notes to `archive/` cleanly. Preserve structure, fix references.

## When to Use

- Project is finished
- Notes are obsolete or superseded
- User says "archive", "clean up", "this is done"
- Part of the weekly-review flow

## Archive Candidates

| Signal | Source |
|--------|--------|
| Tag `status/done` | Explicitly marked complete |
| Tag `status/archived` | Already flagged for archive |
| Inactive project | No edits in 30+ days, no active status tag |
| Stale inbox notes | In inbox > 30 days, user confirms deletion or archive |

## Process

### 1. Identify

List candidates based on signals above. Present to user:

```
core-vault.find_by_tag({ tag: "status/done" })
core-vault.find_by_tag({ tag: "status/archived" })
core-vault.get_stale_inbox({ days: 30 })
```

Combine results into an archive candidate list:

```
Archive candidates:
- projects/old-project/ (status/done, last edit 2026-02-01)
- inbox/stale-note.md (30+ days, no activity)
- knowledge/outdated-api.md (superseded by new-api.md)
```

**Propose, don't act.** Wait for user validation on each item.

### 2. Archive

```
core-vault.archive_note({ path: "note/to/archive.md" })
```

Returns `{ from, to, linksFixed: N }` — moves the note to `archive/` preserving original folder structure, updates tags (sets `status/archived`, removes `status/active`/`status/done`), and fixes all incoming wikilinks atomically.

Note: `archive_note` atomically handles tag changes (removes `status/active`/`status/done`, adds `status/archived`). No separate tag update step needed.

### 3. Confirm

Report: "Archived X notes. Y incoming links fixed."
