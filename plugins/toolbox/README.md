# toolbox

General-purpose Claude Code kit: code audit, authoring helpers for rules, hooks, agents and flows, a secrets guard, output redaction and token-saving command rewrites. Nothing here is tied to a particular machine or vault.

## Options

| Key | Type | Default | Use |
|-----|------|---------|-----|
| `ghq_root` | directory | `~/ghq` | Root of your checkouts (`<root>/<host>/<owner>/<repo>`). Used by the session-start domain detection. |
| `secrets_globs` | string, multiple | none | Extra shell globs the secrets guard refuses to read, edit or mention in a command (e.g. `*/credentials/*`, `*.sqlite`). Newline, comma or JSON array accepted; `~` is expanded. Matched against file paths and against every word of a Bash command. Built-in protections (secrets dir, `.env*`, keys, tool credentials) stay on regardless. |
| `voice_profile` | file | none | Note describing who you are and how you write. Read by the `writing-voice` skill before drafting prose for someone else. |
| `voice_rules_en` | file | none | Optional extra rules for English texts, read after the profile and winning over it. |
| `block_ai_trailer` | boolean | `false` | Enables `no-ai-trailer.sh`: deny commits and PRs whose message carries an AI attribution. |
| `stop_git_check` | string | `off` | Dirty-repo behavior of `stop.sh` at session close: `off` (ignore), `ask` (report and ask the user), `commit` (tell Claude to stage and commit its own changes). Unmerged worktrees are reported in every mode. |

## Skills

| Skill | Use |
|-------|-----|
| `code-audit` | Six-phase audit: recon, custom rules, SAST, triage, exploit, report. |
| `writing-agents`, `writing-flows`, `writing-hooks`, `writing-rules` | Create or update agents, multi-artifact flows, hooks, rules. Each links the official Claude Code docs. `writing-voice` reads the profile from the `voice_profile` option and optional English rules from `voice_rules_en`. |
| `delegate` | Handoff document for a parallel agent, with a collision map. |
| `umami-tracking` | Umami 3.x: audit a site into a tracking plan, then wire the tracker and events. References for tracker options, events, features, reports and frameworks. |

## Hooks

| Script | Event | Matcher | Effect |
|--------|-------|---------|--------|
| `session-start.sh` | SessionStart | all | Prints time of day, `Git: branch @ repo`, domain (`project:<name>` under `ghq_root`, or a one-shot override), stack, available tools. |
| `protect-secrets.sh` | PreToolUse | `Read\|Edit\|Write`, `Bash` | Denies `.secrets/`, `.env*` (not `.example`/`.template`/`.sample`), private SSH keys, `.gnupg/`, `*.pem *.key *.p12 *.pfx *.kdbx`, `/etc/shadow`, `~/.netrc`, `~/.aws/credentials`, `~/.cargo/credentials.toml`, Claude Code and context7 credential files, plus `secrets_globs`. |
| `redact-bash-output.sh` | PreToolUse | `Bash` | Pipes command output through `redact-secrets` so tokens never reach the model. Exit code preserved. Skipped in auto mode (see below). |
| `post-tool.sh` | PostToolUse | `Bash\|Grep\|WebFetch\|Read` | One `updatedToolOutput` per call. On Bash, masks secrets in stdout/stderr first (`redact-secrets`), then compresses through the RTK after_tool pipeline (`rtk hook claude`, RTK >= 1.2.1), so RTK and its recall entry only ever see masked output. rtk absent, failing or over 2 s: the masked output goes out alone. Emits nothing when nothing changed. Does not touch the command, so it works in auto mode. |
| `rtk-rewrite.sh` | PreToolUse | `Bash` | Rewrites commands to `rtk <cmd>` when rtk has a filter. No-op without rtk >= 0.23 and jq. No-op in auto mode (see below). Adapted from the RTK project, see Credits. |
| `no-wait-loop.sh` | PreToolUse | `Bash` | Denies `while/until pgrep -f` loops (match their own command line) and `while/until ...; do sleep` loops without `timeout`. |
| `no-ai-trailer.sh` | PreToolUse | `Bash` | Opt-in (`block_ai_trailer`). Denies `git commit` and `gh pr create|edit` whose message (`-m`, `-F`/`--file`, `--body`, `--body-file`, heredoc) carries an AI attribution: session trailer or link, Claude co-author line, "Generated with Claude Code". Scans the message only, never rewrites the command, so it works in auto mode. |
| `auto-format.sh` | PostToolUse | `Edit\|Write` | Runs shfmt, fish_indent, prettier, ruff/black, stylua, taplo, rustfmt or gofmt when installed. |
| `pre-compact.sh` | PreCompact | all | Saves a context snapshot, keeps the last 10. |
| `stop.sh` | Stop | all | Saves a session snapshot, then blocks close (exit 2) while unmerged worktrees created by the session exist, and, when `stop_git_check` is `ask` or `commit`, while the repo has uncommitted changes. Honours `~/.cache/stop-hook-snooze` (30 min TTL), shared with the vault plugin. |
| `validate-config.sh` | Stop | all | Reports shell hooks with syntax errors and an invalid `settings.json`. Never blocks. |

Bash hooks run in the order redact, rtk, no-wait-loop, no-ai-trailer, protect.

### Auto mode

In auto mode (`permission_mode` is `"auto"`), the server-side classifier reviews a Bash call before PreToolUse hooks run. On older versions, if a hook then changed the input, the call was refused ("a hook changed this call's input after auto mode reviewed it"), and every other call in the same response fails with it. So in auto mode:

- `rtk-rewrite.sh` does nothing. A lone rewritten Bash is accepted (Claude Code 2.1.331), but when a response groups the rewritten Bash with other tool calls, the classifier refuses the other calls ("another call in this response was changed after auto mode reviewed it"). The refusal was seen in an interactive auto session (2026-12-04), not reproduced with `claude -p` (6 runs). No rewrite in auto mode, so no token savings there; `post-tool.sh` compression still applies.
- `redact-bash-output.sh` does nothing: no command wrapping. Redaction moves to `post-tool.sh` (PostToolUse, `updatedToolOutput`), which runs in every mode and only emits when something was masked or compressed.
- Gap: PostToolUse does not fire for failed commands (PostToolUseFailure), and the docs do not list `updatedToolOutput` there. In auto mode, output of a failing command is not redacted.
- Other modes keep the wrap and the rewrite. When `permission_mode` is absent the old behaviour applies.

Tests with fake hook inputs: `bash tests/auto-mode-hooks.sh`. Trailer guard: `bash tests/no-ai-trailer.test.sh`.

## Agents

`builder` (implementation), `researcher` (read-only research), `reviewer` (read-only review), `lead` (session lead).

## Writes

- `${CLAUDE_PLUGIN_DATA}/sessions/`: session snapshots (last 20).
- `${CLAUDE_PLUGIN_DATA}/context/`: pre-compact snapshots.
- `${CLAUDE_PLUGIN_DATA}/domain-override`: optional one-shot domain, consumed at the next session start.
- `~/.cache/stop-hook-snooze`: read only.

## Credits

`hooks/rtk-rewrite.sh` is a modified copy of `hooks/claude/rtk-rewrite.sh` from [rtk-ai/rtk](https://github.com/rtk-ai/rtk), licensed Apache-2.0 (text in `hooks/LICENSE-rtk`). Change: it passes through in auto permission mode.

## Requirements

jq. Optional: rtk, perl (redaction), and the formatters listed above.
