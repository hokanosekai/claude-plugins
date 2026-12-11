# veille

Daily intelligence from RSS, inside Claude Code. `/veille` catches up on missed days, scores each item against your relevance profile and your vault, and digs the best ones into knowledge notes. `/veille-init` sets it all up from a short interview.

## Options

| Key | Type | Default | Use |
|-----|------|---------|-----|
| `vault_path` | directory | required | Vault root. Same value as the vault plugin. |
| `veille_profile` | string | `veille-profile.md` | Relevance profile note, relative to the vault. Written by `/veille-init`. |
| `db_path` | string | `~/.local/share/veille/veille.db` | SQLite file shared by the MCP server and the fetch timer. The server expands `~`. |
| `typesafe_key` | string, sensitive | none | Optional. Enables the Jev second opinion. Only ever reaches the MCP server environment, never skill text, never a file this plugin writes. |
| `typesafe_api_url` | string | `https://api.typesafe.ai` | System One base URL. A LiteLLM proxy serves the same `/v1/systemone`: point here, put a LiteLLM virtual key in `typesafe_key`. Needs veille-vault-mcp > 0.1.0. |
| `jev_model` | string | `jev-latest` | Model sent to System One: `typesafe/jev-latest` behind LiteLLM. |
| `jev_min_confidence` | number | `0.7` | Divergences below this confidence are counted, not listed. |
| `fetch_schedule` | string | `*-*-* 07,13,19:00:00` | systemd `OnCalendar` expression for the background fetch. |

## Flow of `/veille`

1. Find the unprocessed window (last daily note to today, 14 days max).
2. `fetch_feeds` once for the whole window.
3. Build the pool from `get_briefing`, one call per day.
4. Score with the `veille-score` workflow (or `veille-score-file` for big pools): high, medium, low.
5. Optional second opinion (`second_opinion`): Jev flags divergences, never decides.
6. Present missed and today, low tier folded.
7. Route: high is dug automatically (`veille-dig`), medium is chosen by you, low is dropped.
8. `write_note` per day marks the window as done, then a one-line recap.

`/veille feeds` lists, adds, removes and re-enables topics and feeds. Give it a site URL and it finds the feed.

## `/veille-init`

Run it once, and again with a flag when things change.

- Interview in 5 to 7 screens: terrain, target, what is worth a note, what is shown but not dug, noise, languages, volume.
- Derives 3 to 6 topics, you rename or merge.
- Proposes feeds from `feeds/starter.json` plus discovery, validates each one, you pick.
- Writes the profile, an anonymous scorer rubric, severity patterns, and (on explicit yes) the systemd fetch timer.
- `--feeds-only` redoes topics and feeds. `--profile-only` redoes profile, rubric and severity.

## Dependencies

- The `vault` plugin (declared dependency). Notes follow its frontmatter and tag rules.
- Node, to run the `veille-vault` MCP server. `.mcp.json` pins `@hokanosekai/veille-vault-mcp` to an exact version. To bump: `npm view @hokanosekai/veille-vault-mcp version`, edit the version in `.mcp.json`, run `timeout 60 npx -y @hokanosekai/veille-vault-mcp@<version> --help`, then bump the plugin version in `.claude-plugin/plugin.json`.
- systemd user session, optional. Without it the timer is skipped and you fetch from `/veille`.
- qmd, optional. Used for vault matching and dedup before writing a note.

## What it writes where

| What | Where |
|------|-------|
| Relevance profile | `<vault_path>/<veille_profile>` |
| Knowledge notes from dig | `<vault_path>/<topic folder>/<slug>.md` |
| Daily notes | `<vault_path>/knowledge/veille/<date>.md` (`VEILLE_DAILY_DIR` overrides) |
| Rubric and severity patterns | `${CLAUDE_PLUGIN_DATA}/rubric.json`, `severity.json` |
| Feed database | `db_path` |
| Fetch timer | `~/.config/systemd/user/veille-fetch.{service,timer}` |

## Files

- `skills/veille`, `skills/veille-init`: the two skills.
- `workflows/`: `veille-score`, `veille-score-file`, `veille-dig`.
- `skills/veille-init/templates/`: profile template in English (`veille-profile.md`) with a French variant (`veille-profile.fr.md`) used when the interview is in French, plus rubric, severity and systemd templates.
- `feeds/starter.json`: verified starter feeds by theme.
- `scripts/discover-feed.sh`: feed discovery fallback when the MCP is not loaded.
