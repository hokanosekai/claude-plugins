---
name: veille
description: veille, briefing, daily briefing, news, catch up news, rattrape veille. Daily intelligence - catch up missed days plus today, score by relevance, dig the best into vault notes. Subcommand `feeds` manages topics and feeds.
argument-hint: "[feeds]"
---

# Veille

One flow, working by default. `/veille` catches up on missed days, shows today's items from the configured topics, filters by relevance, and captures the most relevant into the vault.

First run? Use `/veille-init` to build the profile, topics and feeds.

## Paths

- `VAULT` = `${user_config.vault_path}`
- `PROFILE` = `${user_config.vault_path}/${user_config.veille_profile}`
- Daily notes: `<VAULT>/knowledge/veille/<date>.md` by default. The MCP server writes them to `VEILLE_DAILY_DIR` when that variable is set, so check the folder `write_note` actually reports if you changed it.
- Scratch files: `${CLAUDE_PLUGIN_DATA}/tmp/`

If `PROFILE` does not exist, stop and tell the user to run `/veille-init --profile-only`.

## Usage

- `/veille` runs the full flow.
- `/veille feeds` manages topics and feeds.

## Process

### 1. Window
State = existence of `<date>.md` in the daily-notes folder. Unprocessed days run from the last day with a note up to today. `days_back` = today minus the most recent processed day, capped at 14.

### 2. Fetch
Call MCP `fetch_feeds({ days_back })`. One call covers missed days and today.

### 3. Pool
For each day of the window, call MCP `get_briefing({ date })`. Aggregate into `[{ id, title, url, topic, date }]`. The MCP already deduplicates.

### 4. Scoring
Delegate to the `veille-score` workflow:

`Workflow({ name: "veille-score", args: { pool, profilePath: "<absolute PROFILE path>", qmdCollection: "${user_config.qmd_collection}" } })`

Above 60 items, or for a multi-day catch-up, write the pool as `[{ id, t, k }]` (id, title, topic) to `${CLAUDE_PLUGIN_DATA}/tmp/pool-<date>.json` and call:

`Workflow({ name: "veille-score-file", args: { poolPath: "<absolute path>", count: <n>, profilePath: "<absolute PROFILE path>", qmdCollection: "${user_config.qmd_collection}" } })`

Both return `scored[]` as `{ id, pertinence: haute|moyenne|basse, pourquoi, matchVault }`. Join the score to the pool.

### 4 bis. Second opinion (Jev)
Optional and degradable. Claude's scoring stays the reference. Jev signals, never decides.

Call MCP `second_opinion({ items: pool, claudeScores: scored, minConfidence: ${user_config.jev_min_confidence} })`.

- `available: false`: continue the flow and say why in one line in the recap (`reason`).
- `divergences[]`: list only those at or above the threshold. The rest are counted, not listed (`counts`).
- Never auto-dig or downgrade an item when Jev's confidence is under 0.2.
- Always send the same pool you scored, so both scorers judge identical items.

### 5. Unified output (present BEFORE routing)
Sort by relevance, then date. Write in the language of the profile.
- `## Missed (D-N to D-1)`: only when the window goes beyond today.
- `## Today`
- High and medium items, each with its `pourquoi` line. The low tier is folded: a count only ("+N low-relevance items, folded").
- If the second opinion ran: `## Divergences (Jev)`, one line per case, `claude -> jev (confidence) title`. Nothing to show means both scorers agree: print nothing.

### 6. Three-tier routing
- **High**: auto-dig the whole tier. Resolve the vault folders first: call `list_topics`, build `topicFolders: { "<topicId>": "<folder>" }` from it. With 2 items or more: `Workflow({ name: "veille-dig", args: { itemIds: [...], vaultPath: "<VAULT>", topicFolders, today: "<YYYY-MM-DD>", qmdCollection: "${user_config.qmd_collection}" } })`. With 1 item: dig inline. The workflow's dedup guard prevents vault duplicates. Optional `fallbackFolder` (the vault's knowledge folder, default `knowledge`) is where topics missing from `topicFolders` land. `today` is mandatory (the workflow can't call `new Date()`; without it notes get empty `created:` dates).
- **Medium**: **AskUserQuestion** with `multiSelect: true`, options = medium items (max 4 per question, 2 questions max). Selected items get dug the same way.
- **Low**: logged drop. No dig, no question. Listed folded in the daily note (step 7).

### 7. Daily note (marks the window as processed)
For each day of the window, call MCP `write_note({ date })`. File existence is the state for the next run. The low tier appears folded there.

### 8. Recap
Final report: `Missed: X days · Today: Y items · Dug: Z notes (D already in vault) · Folded: N`. Add one line if the second opinion was unavailable.

## Free follow-up
Outside the flow, the user can ask "dig X": on-demand dig (`get_item`, research, note, or the `veille-dig` workflow with the same args as step 6).

## `feeds` subcommand
Manage topics and feeds. Nothing else.

- List: `list_topics` (topics with feed counts), `list_feeds`.
- Topics: `manage_topic({ action: add|update|remove|enable|disable, id, label?, folder?, tag?, order? })`.
- Feeds: `manage_feed({ action: add|remove|enable|disable, url, name, topic })`. The topic must exist. Re-enable a feed disabled by repeated errors, or change its topic.
- When the user gives a site URL instead of a feed URL: `discover_feed({ pageUrl })`, then `validate_feed({ url })` on the candidate. Show name, items, last published, and add only after confirmation. If the MCP is not loaded, use `${CLAUDE_PLUGIN_ROOT}/scripts/discover-feed.sh <page-url>`.
- A feed with no item in 180 days is stale: say so before adding.

## Notes
- jq for JSON, never python.
- Never invent items the MCP did not return.
- Knowledge notes must be readable cold, six months later.
- `get_trends` and weekly summaries are out of scope.
