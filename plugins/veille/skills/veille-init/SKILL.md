---
name: veille-init
description: veille init, init veille, setup veille, configure feeds, veille profile. Interview the user, derive topics, propose and validate feeds, write the relevance profile, the distilled rubric, the severity patterns and the fetch timer. Flags --feeds-only and --profile-only.
argument-hint: "[--feeds-only | --profile-only]"
---

# Veille init

Builds everything `/veille` needs: relevance profile, topics, feeds, scorer rubric, severity patterns, background fetch timer. Idempotent and interactive. Nothing is added or written silently.

## Paths

- `VAULT` = `${user_config.vault_path}`
- `PROFILE` = `${user_config.vault_path}/${user_config.veille_profile}`
- `DATA` = `${CLAUDE_PLUGIN_DATA}` (create it if missing)
- Templates: `${CLAUDE_PLUGIN_ROOT}/skills/veille-init/templates/`
- Starter feeds: `${CLAUDE_PLUGIN_ROOT}/feeds/starter.json`
- `VPROFILE` = the vault plugin's profile written by `/vault-init`, when it exists (read it with jq, never python):

```bash
ls ${CLAUDE_PLUGIN_DATA}/../vault-*/vault-profile.json 2>/dev/null | head -1
```

  Folders come from `VPROFILE` (`.folders.knowledge`, `.folders.hub`, `.types`); without it, use the defaults named below.

Use jq for JSON, never python.

## Flags

- `--feeds-only`: run steps 3 and 4 only (topics and feeds), reuse the existing profile for context.
- `--profile-only`: run steps 1, 2 and 5a to 5c only (profile, rubric, severity).
- No flag: all steps.

## Procedure

### 1. State check
Call `list_topics`. If it returns topics AND `PROFILE` exists AND no flag was given: say init was already done (topic count, profile path), offer `--feeds-only` / `--profile-only`, and stop.

### 2. Interview
Use AskUserQuestion, 5 to 7 screens, `multiSelect: true` where it makes sense. Free text goes through "Other".

Prefill first. Look in the vault for a note tagged `profile` or named `profil*` / `profile*`: search the whole vault with `rg -l`, or the folders of `VPROFILE` that hold personal notes when it names any (types `personal`, `person`, `profile`). Without a profile, check the vault root. If one exists, read it, prefill answers from it, and skip the questions it already answers (confirm in one line what you reused).

Screens:
1. **Technical terrain**: languages, infra/devops, security domains, tools.
2. **Professional target**, or none.
3. **What deserves a knowledge note** ("high"): propose examples derived from screen 1 (for instance "CVE or exploit on my stack", "release of a tool I use") plus free text.
4. **Non-tech interests to PRESENT but not dig** ("medium"): geopolitics, business/markets, space, science, culture, none.
5. **Explicit noise** ("low"): propose common noise (funding rounds, AI hype, consumer product launches) plus free text.
6. **Source language(s)**: en, fr, both.
7. **Daily volume**: light (~10 items), normal (~30), heavy (60+). Maps to feeds per topic: about 2, 3-4, 5-6.

Interview language: the language the user writes in. It picks the profile template in step 5a.

### 3. Topics
Derive 3 to 6 topics from the answers. Each has: `id` (kebab-case ASCII), `label`, `folder`, `tag`, `order`.

Folder = `<knowledge folder>/<id>`. The knowledge folder is `.folders.knowledge` of `VPROFILE`; if there is no profile or the value is null, default to `knowledge`.

Show the table (id, label, folder, tag, order). One AskUserQuestion lets the user rename, merge or drop topics. Then write each with `manage_topic({ action: "add", ... })`. Skip topics that already exist.

### 4. Feeds
For each topic:

1. Start from `feeds/starter.json`, keeping themes that match the topic, filtered by the user's language(s) and the volume from screen 7.
2. For terrain items not covered, `WebSearch` "<term> blog rss" and "<term> security advisories feed". Run `discover_feed({ pageUrl })` on 2 to 4 candidate sites per topic. Without the MCP, use `${CLAUDE_PLUGIN_ROOT}/scripts/discover-feed.sh <page-url>`.
3. Validate EVERY candidate with `validate_feed({ url })`. Drop `ok: false`. Flag as stale any feed whose `lastPublished` is older than 180 days.
4. Present per topic: name, url, item count, last published. AskUserQuestion with `multiSelect: true`.
5. Add the chosen ones with `manage_feed({ action: "add", url, name, topic })`. Never add silently.

### 5. Write
Ask before overwriting an existing file.

**a. Profile.** Render the template into `PROFILE`: `templates/veille-profile.md` (English), or `templates/veille-profile.fr.md` when the interview was in French. Replace every `{{...}}` from the interview answers; `{{high}}`, `{{medium}}`, `{{low}}` are the three tiers (the scorer maps them to `haute` / `moyenne` / `basse`). Use the vault plugin's `core-vault.create_note` when available, else the Write tool. Frontmatter: `title`, `created`, `type` (`{{note_type}}`: the first of `personal`, `note`, `knowledge` found in the `types` of `VPROFILE`, else the first closed type; `note` when there is no profile), `tags: [veille, relevance]`, `description`. Respect the vault's frontmatter rules if they are loaded.

**b. Rubric.** Write `DATA/rubric.json` from `templates/rubric.json`. It is a DISTILLED version of the profile for the second opinion, written from the answers: terrain, definitions of high, medium and low, counter-examples. It must contain NO name, city, school, employer or job target. Re-read it before saving and strip anything personal.

**c. Severity.** Write `DATA/severity.json` from `templates/severity.json`. Keep the generic patterns. Add one release pattern per declared tool or language, built from the answers, for example:

```
\brust \d+\.\d+
\bkubernetes v?\d+\.\d+
```

Remove the placeholder entry. Validate with `jq empty`.

**d. Fetch timer.** Render `templates/veille-fetch.service` and `.timer`:

- `{{schedule}}` = `${user_config.fetch_schedule}`
- `{{vault_path}}` = `${user_config.vault_path}`
- `{{db_path}}` = `${user_config.db_path}`, with a leading `~` replaced by `%h`
- `{{fetch_cmd}}` = the `veille-vault-fetch` binary of the same npm package and version as the MCP server. `.mcp.json` runs the server through `npx -y <package>@<version>`, so there is no local path to resolve; run the binary through npx with the pinned package. systemd needs absolute paths, so resolve npx first:

```bash
NPX=$(command -v npx)
PKG=$(jq -r '.["veille-vault"].args[1]' ${CLAUDE_PLUGIN_ROOT}/.mcp.json)
echo "$NPX -y --package=$PKG veille-vault-fetch"
```

  If `npx` is installed by a version manager (mise, nvm), its directory is not in systemd's PATH: add `Environment=PATH=<dir of node>:/usr/bin:/bin` to the service when `node` is not in `/usr/bin`.

Show the rendered units and ask for an explicit yes. Only then write them to `~/.config/systemd/user/` and run:

```bash
systemctl --user daemon-reload && systemctl --user enable --now veille-fetch.timer
```

If `systemctl --user` is unavailable, skip with a one-line note. On a no, write nothing.

**e. First fetch.** Call `fetch_feeds({ days_back: 1 })`. Print a one-line summary (items fetched, feeds in error).

### 6. Report
- Topics created.
- Feeds added per topic.
- Files written (profile, rubric, severity, units).
- Timer state (`systemctl --user is-active veille-fetch.timer`, or skipped).
- How to rerun: `/veille-init --feeds-only`, `/veille-init --profile-only`, `/veille feeds`.

## Rules
- Never write the TypeSafe API key anywhere. It only reaches the MCP server through its environment.
- Never invent feeds. Every feed added passed `validate_feed`.
- The rubric stays anonymous. The profile may be personal, the rubric never.
