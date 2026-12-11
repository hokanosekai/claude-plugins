---
name: capture-to-knowledge
description: capture to knowledge, raw info to note, structure this, turn this into notes, note from conversation. Full pipeline: raw info → classify → capture → triage → link → verify. Orchestrates vault-capture + vault-triage + vault-search.
---

# Capture to Knowledge

## Overview

The daily flow: raw info becomes a structured note at the right place in the vault.

## Goal

Information captured correctly, classified, placed, linked, discoverable.

## Success Condition

Note exists in the right folder, has valid frontmatter, is linked to at least one existing note, and is reachable via its zone hub.

## Stages

### Stage 1 — Capture
- **Skill:** vault-capture
- **Input:** raw information (from conversation, user request, or external source)
- **Output:** note in `inbox/` or directly in target folder
- **Rules:** `vault-frontmatter` rule, `vault-tags` rule, `vault-governance` rule

### Stage 2 — Classify & Place
- **Skill:** vault-triage (if note went to inbox) or vault-capture (if placed directly)
- **Input:** inbox note
- **Output:** note moved to correct folder with complete frontmatter
- **Rules:** `vault-frontmatter` rule, `vault-tags` rule

### Stage 3 — Link
- **Input:** placed note
- **Output:** note with markdown links to related notes + incoming links where relevant
- **Action:** search for related notes (vault-search; without qmd it falls back to `rg`, see vault-search), add markdown links `[text](path.md)` in both directions

### Stage 4 — Verify
- **Input:** final note
- **Checks:**
  - Frontmatter valid? (per `vault-frontmatter` rule)
  - Tags correct? (per `vault-tags` rule)
  - At least one outgoing markdown link?
  - Index file updated if the note is in a project folder?

## Role vs vault-capture

| | vault-capture | capture-to-knowledge |
|-|--------------|---------------------|
| Role | Create one atomic note correctly | Orchestrate the full pipeline |
| Scope | 1 note | Capture, triage, linking, verification |
| When | Destination and type are obvious | Raw info with no clear structure |
| Calls | (leaf) | vault-capture, vault-triage, vault-search, knowledge-fetch |

Use `capture-to-knowledge` for the full flow. Use `vault-capture` directly when you already know where and how to file the note.

## When to Short-Circuit

If the destination is obvious and dedup is clear, skip Stage 2 (triage). Go straight from capture to placement. Triage is for uncertain cases.
