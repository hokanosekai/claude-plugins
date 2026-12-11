---
name: vault-triage
description: triage, process inbox, clean inbox, empty inbox, classify notes. Classify, move, link pending inbox notes to correct vault folder. Interactive — never silent.
---

# Vault Triage

## Overview

Empty the inbox. For each note: classify, fix frontmatter, move to the right folder, link.

## When to Use

- Inbox has pending notes
- User says "triage", "clean inbox", "process inbox"
- Part of the weekly-review flow

## Process

### 0. Stale Check

```
core-vault.get_stale_inbox({ days: 7 })
```

If notes returned: flag them — these have been pending > 7 days. Propose: triage now, or escalate to archive consideration.

### 1. List Inbox

```
core-vault.get_inbox()
```

Returns `[{ path, title, created, tags }]`. Notes are ordered by creation date.

Folder names (`inbox/`, `knowledge/`, ...) come from `vault-profile.json` (`folders.*`) when it exists; the paths below show the defaults.

### 2. For Each Note

**Propose, don't act silently.** Present each note to the user:

```
inbox/capture-topic.md
  Type: knowledge
  Destination: knowledge/security/topic.md
  Tags to add: concept/x, tool/y
  Missing frontmatter: description
```

Wait for user validation before moving.

### 3. On Validation

- Move to destination folder:

  ```
  core-vault.move_note({ from: "inbox/note.md", to: "knowledge/security/note.md" })
  ```

  Returns `{ from, to, linksFixed: N }` -- incoming wikilinks are fixed atomically.

- Fix frontmatter (add missing fields per `vault-frontmatter` rule):

  ```
  core-vault.update_frontmatter({ path: "knowledge/security/note.md", fields: { description: "..." } })
  ```

- Remove `status/pending-review` tag:

  ```
  core-vault.remove_tag({ path: "<note>", tag: "status/pending-review" })
  ```

- Add appropriate tags per `vault-tags` rule:

  ```
  core-vault.add_tags({ path: "<note>", tags: ["<tag1>", "<tag2>"] })
  ```
- Link to related notes

### 4. On Rejection

User says skip or delete — respect the choice. Don't argue.

### 5. Post-Triage

- Update `index.md` in project folders if notes were placed there (via `core-vault.update_frontmatter` or direct edit)
- Report: "Inbox: X notes triaged, Y remaining"
- If inbox empty: "Inbox clean."
