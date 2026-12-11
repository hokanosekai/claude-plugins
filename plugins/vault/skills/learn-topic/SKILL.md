---
name: learn-topic
description: learn about, deep dive, research topic, I want to learn, explain deeply, teach me, study. Interactive deep-dive: scope → research → concept map → atomic notes → index. 3 depths: surface/moderate/deep.
---

# Learn Topic

## Overview

**Turn a topic into structured, linked knowledge notes in the vault.**

This flow takes a subject, scopes it with the user, researches it, and produces atomic notes in `knowledge/`. Interactive at every stage — the user validates before anything is written.

## When to Use

- User says "I want to learn about X", "deep dive on X", "explain X"
- User provides a link/doc and says "turn this into notes"
- User wants to build knowledge on a new domain

Do NOT use for:
- Quick factual questions (just answer)
- Project-specific docs (use vault-capture directly)
- Existing knowledge review (use vault-search)

## Inputs

| Input | Required | Example |
|-------|----------|---------|
| Topic | yes | "eBPF", "OAuth2 PKCE", "Zig memory model" |
| Depth | no (ask) | `surface` (1-3 notes) / `moderate` (4-7) / `deep` (8+) |
| Sources | no | URLs, PDFs, local files provided by user |

## Stages

### Stage 1 — Scope

**Goal:** define exactly what to learn, at what depth, with what the user already knows.

**1a. Search existing knowledge**

Use knowledge-fetch (qmd) to find what the vault already contains:

```
Step 2: qmd.query(query="<topic>", collection="${user_config.qmd_collection}", n=5)   → text passages
Step 3: vault-search for tags/frontmatter if needed
```

If `capabilities.qmd` is false in the vault profile (or qmd is not installed): same as knowledge-fetch without qmd (`rg -il` on the vault + `core-vault.get_note`, gap detection off).

**1b. Report findings to user**

Present what exists:

```
Existing knowledge on "eBPF":
- knowledge/security/ebpf-basics.md (created 2026-03-15, covers: intro, use cases)
- knowledge/tools/bpftrace.md (created 2026-03-20, covers: tracing commands)
- No notes on: eBPF verifier, map types, XDP, CO-RE

Your current coverage: surface level. Gaps: internals, advanced patterns.
```

If unsure about the user's level, ask:

```
AskUserQuestion: "You have 2 notes on eBPF basics. What angle do you want?
- Deepen internals (verifier, maps, program types)
- Practical patterns (XDP, tracing, security monitoring)
- Both
- Something else?"
```

**1c. Agree on depth**

If user didn't specify:

```
AskUserQuestion: "Depth?
- Surface (1-3 notes, overview + key concepts)
- Moderate (4-7 notes, concept breakdown with links)
- Deep dive (8+ atomic notes, full dependency tree)"
```

**1d. Output:** scoped topic, depth, list of gaps to fill.

### Stage 2 — Research

**Goal:** gather information from web + user sources.

**2a. User sources first**

If the user provided files/URLs, read them first. These are primary sources — the web research complements, not replaces.

For user-provided URLs, use Defuddle to extract clean content:
```bash
defuddle parse <url> --md
```
Use WebFetch only for `.md` raw files, APIs, or JSON endpoints.

**2b. Web research**

Search for:
- Official documentation
- High-quality tutorials / explanations
- Recent articles (prefer 2024+)

Discovery: WebSearch. Reading pages:
- **Defuddle** by default: `defuddle parse <url> --md` — lower tokens, cleaner output
- **Bright Data** for paywalled or JS-heavy pages (if MCP server available)
- **WebFetch** for `.md` raw files and APIs only

**2c. Build concept map**

From all sources, extract:
- Core concepts (what needs its own note)
- Dependencies ("to understand X, you need Y first")
- Relationships between concepts

**2d. Propose note plan to user**

```
AskUserQuestion: "Here's the note plan for eBPF (deep dive):

Dependency order:
1. ebpf-overview.md — what it is, why it matters
2. ebpf-architecture.md — kernel VM, hooks, program types
3. ebpf-verifier.md — safety model, constraints
4. ebpf-maps.md — data structures, map types
5. ebpf-program-types.md — kprobes, tracepoints, XDP, cgroup
6. ebpf-xdp.md — express data path, packet processing
7. ebpf-co-re.md — compile once, run everywhere
8. ebpf-tooling.md — bcc, bpftrace, libbpf

Sources:
- [official docs] https://ebpf.io/...
- [your file] security/ebpf-research.pdf
- [article] https://...

Adjust? Add/remove notes? Change order?"
```

Wait for validation. User may say "skip 6 and 7", "merge 4 and 5", "add a note on security use cases".

### Stage 3 — Write

**Goal:** produce atomic notes in the vault, one by one.

For each note in the validated plan:

**3a. Draft the note**

Structure:

```markdown
---
title: '<Topic> — <Concept>'
created: 'YYYY-MM-DD'
type: knowledge
tags:
  - <domain tags>
  - <concept tags>
sources:
  - <URLs and file references>
description: <one-line summary>
---

# <Concept>

## What
Definition, core idea.

## Why
Why this matters, what problem it solves.

## How
How it works, key mechanisms.

## Links
- Depends on: [previous-note](knowledge/domain/previous-note.md)
- Related: [existing-vault-note](knowledge/domain/existing-vault-note.md)
- Next: [next-note-in-series](knowledge/domain/next-note-in-series.md)
```

**3b. Capture**

Use vault-capture:
- Dedup check
- Place in `knowledge/<domain>/`
- Frontmatter per rules
- Link to previous notes in the series + existing vault notes

**3c. Show progress**

After each note, brief confirmation:

```
Created knowledge/security/ebpf-verifier.md
  → linked to [ebpf-architecture](ebpf-architecture.md), [ebpf-overview](ebpf-overview.md)
  → 3/8 notes done
```

### Stage 4 — Map

**Goal:** create a navigable entry point for the series.

**4a. Index note**

If 3+ notes were created, produce an index note:

```markdown
---
title: '<Topic> — Index'
created: 'YYYY-MM-DD'
type: knowledge
tags:
  - <domain>
description: Map of notes on <topic>
---

# <Topic>

## Overview
<1-2 sentence summary of what was covered>

## Notes (dependency order)
1. [ebpf-overview](ebpf-overview.md) — what and why
2. [ebpf-architecture](ebpf-architecture.md) — kernel VM, hooks
3. [ebpf-verifier](ebpf-verifier.md) — safety model
...

## Sources
- <aggregated source list>

## Gaps
- <topics identified but not covered — future learning>
```

**4b. Link to hub**

The hub-knowledge uses dataview, so new notes are auto-discovered. No manual hub update needed.

**4c. Final report**

```
Learn session complete: "eBPF"
  - 8 notes created in knowledge/security/
  - Index: knowledge/security/ebpf-index.md
  - Sources: 3 web, 1 user-provided
  - Gaps noted: eBPF LSM, Cilium integration
```

## Depth Guide

| Depth | Notes | Coverage | Time |
|-------|-------|----------|------|
| Surface | 1-3 | Overview + key concepts | Quick |
| Moderate | 4-7 | Concept breakdown, dependencies | Medium |
| Deep dive | 8+ | Full atomic notes, dependency tree, index | Long |

## Rules

- **Interactive:** validate scope, note plan, and index with user before/after
- **Atomic:** 1 concept = 1 note. If a note covers 2 distinct concepts, split
- **Linked:** every note links to at least one other note (dependency or relation)
- **Sources cited:** every note references where the info came from (URL or file path)
- **User sources are primary:** if user provided files, cite them. Web complements
- **Existing knowledge respected:** don't re-explain what's already in the vault — link to it
- **Gaps are explicit:** if something wasn't covered, note it in the index for future sessions
- **FR/EN mix:** same as the rest of the vault

## Dependencies

### Rules
- `vault-frontmatter` rule (note structure)
- `vault-tags` rule (tag conventions)
- `vault-governance` rule (naming, linking, structure)

### Skills
- vault-search (stage 1: find existing knowledge)
- vault-capture (stage 3: create notes)
