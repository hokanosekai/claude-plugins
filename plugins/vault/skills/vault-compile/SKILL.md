---
name: vault-compile
description: compile, weekly review, weekly summary, weekly recap. Aggregate 7 dailies into a weekly journal. Group by project, synthesize journal. Optional: triage + health + archive.
---

# Vault Compile

## Overview

Read the week's daily logs, aggregate by project, produce a weekly summary.

## When to Use

- End of week or Monday morning
- User says "compile", "weekly", "weekly recap"
- Part of the weekly-review flow

## Process

### 1. Collect Dailies

Use daily-vault MCP to fetch the week's logs:

```
daily-vault.list_dailies({ from: "<monday-date>", to: "<sunday-date>" })
```

For each day returned, read via `daily-vault.get_daily({ date: "<date>" })`.

If some days are missing, note it — don't invent content.

### 2. Aggregate by Project

Parse `### HH:MM - <Topic>` headings from each daily. Group entries by project/topic, not by day.

### 3. Synthesize Journal

Read `## Journal` sections from each daily. Produce a cohesive summary of the week's context — NOT a copy-paste of each day, a synthesis.

### 4. Write Weekly

Where the note goes comes from the vault profile (`vault-profile.json`, written by `/vault-init`):

- folder: the weekly journal folder of the vault, `<folders.journal>/weekly/` by default. If the vault already has weekly notes elsewhere, use that folder.
- filename: the `journal.weekly` pattern of the profile (`YYYY-Www.md` by default).
- type and tags: a type and tag that exist in the profile (`types`, `prefixVocab`); `log` and `log/weekly` are the defaults when the profile has no better match.

Create via `core-vault.create_note`:

```
core-vault.create_note({
  path: "<folders.journal>/weekly/YYYY-WXX.md",
  frontmatter: { title: 'YYYY-WXX', type: 'log', tags: ['log/weekly'], period: 'YYYY-MM-DD / YYYY-MM-DD' },
  content: "<markdown body>"
})
```

```yaml
---
title: 'YYYY-WXX'
created: 'YYYY-MM-DD'
type: log
tags:
  - log/weekly
period: 'YYYY-MM-DD / YYYY-MM-DD'
---

## Week
(synthesized journal — personal context, observations across the week)

## Projects
### <Project Name>
- key items grouped from session logs
### <Other Project>
- ...

## Decisions
- notable decisions made this week

## Blocked
- items currently blocked (or "none")
```

### Rules

- Aggregate by project, not by day
- Summarize, don't copy-paste from dailies
- Keep it concise — weekly is a dashboard, dailies have details
- Link to notes referenced in dailies with wikilinks
- If no blocked items: write "none", don't skip the section

## Weekly Review (optional follow-up)

After compiling, propose the full weekly maintenance:

1. **Triage inbox**: `vault-triage` on all notes in the inbox folder
2. **Health check**: `vault-health` for broken links, missing frontmatter, orphans
3. **Archive**: `vault-archive` for status/done notes

Each stage is skippable. Report progress between stages.

Note: these follow-up stages require core-vault MCP (for vault-triage/vault-health/vault-archive to work).
