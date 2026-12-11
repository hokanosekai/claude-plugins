# claude-plugins

Claude Code plugins for running an Obsidian vault, a daily intelligence flow, and a general toolbox.

| Plugin | What it does | Status |
|--------|--------------|--------|
| `vault` | Capture, triage, search, health, archive, weekly compile. `/vault-init` learns your vault's own conventions. | beta |
| `veille` | Daily RSS intelligence: catch up, score against your profile, dig into knowledge notes. `/veille-init` builds profile and feeds. Depends on `vault`. | beta |
| `toolbox` | General skills, hooks and agents: code audit, secrets guard, token-saving command rewrites. | beta |

Extra mods (for example the Android device plugin) live in the separate marketplace [`hokanosekai/claude-code-mods`](https://github.com/hokanosekai/claude-code-mods).

## Install

```bash
claude plugin marketplace add hokanosekai/claude-plugins
claude plugin install vault@hokanosekai
claude plugin install veille@hokanosekai
claude plugin install toolbox@hokanosekai
```

Each plugin asks for its options at install time (vault path, profile, ...). They are listed in each plugin's README and editable later in `/config`.

## Requirements

- Node.js (the MCP servers run on it)
- Optional: [`qmd`](https://github.com/tobi/qmd) for semantic search over the vault (`npm i -g @tobilu/qmd`), `rg`
- Optional: `systemd --user` for the background RSS fetch timer of `veille`

## Develop

The marketplace loads in place when added from a local path: edit, then `/reload-plugins`.

```bash
claude plugin marketplace add <path-to-clone>
claude plugin validate <path-to-clone>
claude plugin validate <path-to-clone>/plugins/vault
for t in <path-to-clone>/plugins/toolbox/tests/*.sh; do bash "$t"; done
```

## Credits

- `plugins/toolbox/hooks/rtk-rewrite.sh` is a modified copy of `hooks/claude/rtk-rewrite.sh` from [rtk-ai/rtk](https://github.com/rtk-ai/rtk), licensed Apache-2.0 (text in `plugins/toolbox/hooks/LICENSE-rtk`). Modified: it passes through without rewriting in auto permission mode.

## License

MIT
