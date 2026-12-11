---
name: debug-to-knowledge
description: note this debug, capture debug, save what we found, debug to knowledge, extract bug, lessons learned. Extract root cause + fix + concepts from debug session → vault knowledge notes.
---

# Debug to Knowledge

## Overview

Turn a debugging session into reusable knowledge. Extracts from the current conversation, a daily log, or a file — produces atomic notes in the vault.

## When to Use

- Just resolved a non-trivial bug
- User says "note this debug", "capture this", "save what we just found"
- After a CTF challenge, security research, or complex troubleshooting
- User wants to turn raw debug notes into clean knowledge

## Sources

The debug context can come from:

| Source | How to access |
|--------|--------------|
| **Current conversation** | Read the conversation history directly — no file needed |
| **Today's daily log** | daily-vault MCP: daily-vault.get_daily() — read today's log, find the relevant session |
| **Specific daily log** | Read `journal/daily/<date>.md` |
| **User-provided file** | Read the file path given by user |

**Ask if ambiguous:**

```
AskUserQuestion: "Where's the debug context?
- This conversation (what we just did)
- Today's daily log
- A specific file: ?"
```

## Stages

### Stage 1 — Extract

Read the source and identify:

| Element | What to look for |
|---------|-----------------|
| **Symptom** | What was happening, how it manifested |
| **Root cause** | Why it was happening |
| **Fix** | What resolved it |
| **Concepts** | Underlying concepts worth noting separately |
| **Tools used** | Commands, techniques that were effective |

Present the extraction to the user:

```
From this debug session I extracted:

Symptom: Container process hanging after fork()
Root cause: PID namespace isolation not propagating signal masks
Fix: Added PR_SET_PDEATHSIG in child process setup
Concepts: PID namespaces, signal propagation, PR_SET_PDEATHSIG
Tools: strace, nsenter

Notes to create:
1. pid-namespace-signal-propagation.md — root cause + fix + lessons
2. pr-set-pdeathsig.md — concept note (if doesn't exist)

Adjust?
```

Wait for user validation.

### Stage 2 — Check Existing

Use vault-search for each concept. If `capabilities.qmd` is false in the vault profile (or qmd is not installed): same as knowledge-fetch without qmd (`rg -il` on the vault + `core-vault.get_note`, gap detection off).

| Situation | Action |
|-----------|--------|
| Note exists, covers this | Link to it, don't duplicate |
| Note exists, partial | Propose enriching with new findings |
| Note doesn't exist | Create new |

Report findings:

```
Existing knowledge:
- knowledge/security/pid-namespaces.md exists (covers basics, not signal propagation)
  → Propose: append signal propagation section
- No note on PR_SET_PDEATHSIG
  → Propose: create new note

OK?
```

### Stage 3 — Write

For each note, use vault-capture.

**Root cause note template:**

```yaml
---
title: '<Issue> — Root Cause'
created: 'YYYY-MM-DD'
type: knowledge
tags:
  - <domain tags>
  - <symptom tags>
sources:
  - '[daily-log](journal/daily/YYYY-MM-DD.md)'  # or "current session"
description: <one-line>
---

# <Issue>

## Symptomes
What was happening, how it manifested.

## Root Cause
Why it was happening — the actual underlying issue.

## Fix
What resolved it, with code/commands if applicable.

## Lecons
What to remember for next time. Patterns to recognize.

## Links
- Source: [daily-log](journal/daily/YYYY-MM-DD.md) or "session of YYYY-MM-DD"
- Related: [existing-note](knowledge/domain/existing-note.md)
```

**Concept note** (for new concepts discovered during debug):

```yaml
---
title: '<Concept>'
created: 'YYYY-MM-DD'
type: knowledge
tags:
  - <domain>
  - <concept tags>
sources:
  - <URLs, man pages, docs>
description: <one-line>
---

# <Concept>

## What
Definition, core idea.

## Why
Why this matters, when you encounter it.

## How
How it works, key mechanisms.

## Links
- Discovered in: [root-cause-note](knowledge/domain/root-cause-note.md)
- Related: [existing-note](knowledge/domain/existing-note.md)
```

Confirm after each note created.

### Stage 4 — Link

- Link root cause note to source (daily log or "current session")
- Link concept notes to root cause note
- Link to any existing vault notes on related topics
- Update project `index.md` if the bug was project-specific

### Stage 5 — Report

```
Debug captured:
  - Updated: knowledge/security/pid-namespaces.md (added signal propagation)
  - Created: knowledge/security/pr-set-pdeathsig.md
  - Source: session of 2026-04-07
  - Links: 3 cross-references added
```

## Depth Control

| Debug complexity | Notes produced |
|-----------------|----------------|
| Simple fix (typo, config) | 1 note if the lesson is non-obvious, 0 if trivial |
| Medium (root cause needed investigation) | 1 root cause note + 0-2 concept notes |
| Complex (multi-day, multiple concepts) | 1 root cause + 3-5 concept notes + links |

**Don't over-capture.** If the fix was obvious and won't help future-you, skip the note. Ask the user if unsure.

## Dependencies

### Rules
- `vault-frontmatter` rule (note structure)
- `vault-tags` rule (tag conventions)
- `vault-governance` rule (naming, linking)

### Skills
- vault-search (check existing)
- vault-capture (create notes)
- daily-vault MCP (read source logs)
