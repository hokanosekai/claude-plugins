---
name: vault-init
description: vault init, init vault, setup vault, vault conventions, rescan vault, check vault setup. Scan the vault, propose its conventions (types, tag prefixes, folders, link style), interview briefly, then write the vault profile and the three vault rules. Flags --rescan (diff against the profile), --check (prerequisites and consistency only) and --compare <rules-dir> (coverage of the generated rules against existing hand-written ones).
argument-hint: "[--rescan | --check | --compare <rules-dir>]"
---

# vault-init

Learn the conventions of THIS vault instead of assuming someone else's. Scan, propose, write. Read-only on the vault.

## Paths

```bash
VAULT="${user_config.vault_path}"
DATA="${CLAUDE_PLUGIN_DATA:-$HOME/.local/state/claude-vault}"
S="${CLAUDE_PLUGIN_ROOT}/skills/vault-init"
mkdir -p "$DATA"
```

`$S/scripts`: `scan.sh`, `propose.sh`, `build-profile.sh`, `validate-profile.sh`, `render.sh`, `coverage.sh`. `$S/templates`: schema, preset, `rules/`.

## Modes

### `--check`

1. `bash $S/scripts/scan.sh "$VAULT" > /tmp/vault-scan.json`
2. Print `prerequisites` (node, qmd, rg, jq) as a short table. node missing = problem, qmd or rg missing = degraded.
3. If `$DATA/vault-profile.json` exists: `bash $S/scripts/validate-profile.sh` on it, then `bash $S/scripts/propose.sh /tmp/vault-scan.json --profile "$DATA/vault-profile.json" | jq '{diff, gaps}'`. Print both.
4. Stop. Write nothing.

### `--rescan`

Same as init, but `propose.sh` gets `--profile "$DATA/vault-profile.json"`. Show only `diff` (new types, new prefixes, folders added or removed) and `gaps`. Ask once (AskUserQuestion): update profile and rules, update profile only, or leave as is. Fold decisions into an answers file (step 3) and continue at step 5. No profile yet: tell the user to run `/vault-init` first.

### `--compare <rules-dir>`

Init as below, plus a coverage report of the rendered rules against the hand-written ones in `<rules-dir>`. Use it once to check the generated rules against hand-written ones before replacing them. Step 5 does the comparison and never installs anything while this flag is set; the user decides after reading the report.

### Default (init)

Steps 1 to 6 below.

## Steps

1. **Scan.** `bash $S/scripts/scan.sh "$VAULT" > /tmp/vault-scan.json`. If it fails, report the error and stop.
2. **Propose.** `bash $S/scripts/propose.sh /tmp/vault-scan.json > /tmp/vault-proposal.json`. Show a compact summary, not the raw JSON:
   - folders with note counts, detected roles (inbox, archive, knowledge, projects, journal, hub)
   - required and recommended fields, then per type (`perType`): the extra required and recommended fields of each type with 5 notes or more
   - closed types, then the tail with counts
   - reserved prefixes with their top example values (`prefixVocab`), then the tail
   - observed structure (`structure.rules`): index.md rules, dominant depth patterns, recurring sub-paths, depth limit (`maxDepth`)
   - hubs (naming, dataview or manual) and journal patterns (daily, weekly), templates (Templater or plain)
   - detected fields: type field (`typeField`), creation date field (`createdField`), tag policy (frontmatter only or mixed), filename style, whether the archive mirrors the root folders
   - link style, prerequisites
   - gaps (notes without frontmatter or type, bad tags)

   If `preset` is true (fewer than 20 notes), say the proposal is the generic preset, not derived from the vault.
3. **Interview.** AskUserQuestion, 4 to 6 questions, only on what the scan cannot decide. Never ask what the scan already answered.
   - Language of the notes (fr, en, mixed).
   - Each tail type: keep as its own type, or alias to a closed type (multiSelect on the ones to keep, then one question for the alias targets).
   - Link style: default is `links.preferred`.
   - Inbox: confirm the detected folder, or create one when `roles.inbox` is null.
   - Archive keeps the original path (default yes).
   - Knowledge folder, only if `roles.knowledge` is ambiguous.
  - Structure rules: "these structure rules were observed, keep them all?" (multiSelect over `structure.rules`, each option is the rule text plus its evidence). Skip it when the list is empty. Unchecked rules go to `dropStructure` as their 0-based indexes in `structure.rules`.

  Ask at most 6 questions in total: merge or skip the optional ones before going past that.

   Write the answers to `/tmp/vault-answers.json`:
   `{"language":"fr","keepTypes":[...],"aliases":{"old":"canonical"},"keepPrefixes":[...],"links":"markdown","folders":{"inbox":"inbox"},"dropStructure":[]}`
   All keys optional. Aliases must point to a closed or kept type.
4. **Prerequisites.**
   - node missing: stop with a clear error, the MCP servers need it.
   - qmd missing: offer `npm i -g @tobilu/qmd`, or continue without. Without it `capabilities.qmd` is false and the skills use `rg` and core-vault.
   - qmd present, no collection for the vault (`qmd collection list`): run `qmd collection add "$VAULT" --name ${user_config.qmd_collection}` then `qmd embed`.
   - qmd present, no `qmd` server in `claude mcp list`: ask first, then `claude mcp add --scope user qmd -- qmd mcp`.

   If the user installed qmd during this step, rerun the scan so `capabilities` is current.
5. **Write.** Never write inside the vault.
   1. Build and validate the profile:
      ```bash
      bash $S/scripts/build-profile.sh /tmp/vault-proposal.json /tmp/vault-answers.json > /tmp/vault-profile.new.json
      bash $S/scripts/validate-profile.sh /tmp/vault-profile.new.json   # must print ok
      cp /tmp/vault-profile.new.json "$DATA/vault-profile.json"
      ```
   2. Render the three rules from the profile plus the folder ownership (not stored in the profile):
      ```bash
      bash $S/scripts/build-profile.sh /tmp/vault-proposal.json /tmp/vault-answers.json --with-ownership > /tmp/vault-render.json
      for r in frontmatter tags governance; do
        bash $S/scripts/render.sh /tmp/vault-render.json "$S/templates/rules/vault-$r.md" "$VAULT" > "/tmp/vault-$r.md"
      done
      ```
      Blank folder or prefix descriptions render as `(describe)`. When the user gave any, write them to `/tmp/vault-descriptions.json` as `{"folders":{"<folder>":"text"},"prefixes":{"<prefix>":"text"}}` and add `--descriptions /tmp/vault-descriptions.json` to each `render.sh` call. Otherwise leave them.
   3. With `--compare <rules-dir>`: run the coverage report, save it to `$DATA/vault-coverage.md`, show it, then stop before installing.
      ```bash
      mkdir -p /tmp/vault-rendered && cp /tmp/vault-{frontmatter,tags,governance}.md /tmp/vault-rendered/
      bash $S/scripts/coverage.sh /tmp/vault-rendered "<rules-dir>" | tee "$DATA/vault-coverage.md"
      ```
      Pass the three vault rule file names as extra arguments when `<rules-dir>` also holds unrelated rules. The heuristic compares identifiers and numbers, so translations and example values show up as not covered: read the list, do not trust the count.
   4. Install each rule to `~/.claude/rules/vault-$r.md`:
      - missing: write it.
      - exists WITHOUT the line `generated by vault-init on`: ask before overwriting, show a diff.
      - exists with the marker: compare both files ignoring the marker line. Same: skip. Different (marker date differs and content changed, or the user edited it): show the diff, ask.
      - Never overwrite on a "no". Idempotent: a second run with the same answers changes nothing.
6. **Report.** What was written and where, the gaps still open, the prerequisites state, and the two commands to rerun: `/vault-init --rescan`, `/vault-init --check`.

## Notes

- Tail types and prefixes are decisions for the user. Do not drop them silently.
- The profile drives `vault-lint` (allowed types, required fields, tag prefixes) and the folder names in vault-capture and vault-triage.
- Rules are path-gated on `**/<vault folder name>/**/*.md` (relative glob, absolute paths never match): they load only when vault files are touched.
- Scan counts exclude notes under dot-folders and under the detected templates and assets folders.
- Nothing is assumed about names: the type field (`type`, `kind`, `category`, ...), the creation date field, hub folder and naming pattern, journal folder and filename family, index files (`index.md`, `README.md`, ...), assets and templates folders all come from what the vault contains. Only the inbox and archive folders are recognised by name (after dropping a numeric prefix).
