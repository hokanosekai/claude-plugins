---
name: writing-hooks
description: writing hooks, create hook, new hook, update hook. Create/update Claude Code hooks — shell, HTTP, or prompt hooks on lifecycle events.
---

# Writing Hooks

## Overview

**A hook is a deterministic automation, not a guideline.**

Hooks are shell commands, HTTP endpoints, or LLM prompts that execute automatically at specific points in Claude Code's lifecycle. Unlike rules (advisory context Claude reads), hooks are **guaranteed to execute** — they run outside of Claude's decision-making.

**Core principle:** If something MUST happen every time without exception, it's a hook. If it's guidance Claude should follow, it's a rule. If it's a procedure Claude runs on demand, it's a skill.

**Official guidance:** For the complete hook specification (events, input schemas, output formats, exit codes), see the official docs: https://code.claude.com/docs/en/hooks

## When to Use

Use this skill when:

- creating a new hook script for Claude Code
- updating an existing hook's behavior or matching
- configuring hooks in settings.json
- deciding between a hook vs a rule vs a skill

Do NOT use for:

- writing rules (advisory constraints) → use writing-rules
- writing skills (on-demand procedures) → use writing-skills
- writing agent definitions → use writing-agents

## Hook vs Rule vs Skill

| Need | Mechanism | Example |
|------|-----------|---------|
| "MUST happen every time, no exceptions" | Hook | Lint after every file write |
| "Claude should follow this convention" | Rule | Use 2-space indentation |
| "Claude runs this on demand" | Skill | Triage the inbox |

**Decision test:** Can Claude rationalize skipping it? If yes → rule or skill. If no, it must happen → hook.

## Hook Types

### Command Hook
Shell script executed by Claude Code. Most common type.

```json
{
  "type": "command",
  "command": "/path/to/script.sh"
}
```

### HTTP Hook
POST request to an endpoint. For external integrations.

```json
{
  "type": "http",
  "url": "http://localhost:8080/hooks/event",
  "timeout": 30
}
```

### Prompt Hook
LLM evaluates a prompt with hook context. For soft validation.

```json
{
  "type": "prompt",
  "prompt": "Review this tool call for security issues: $ARGUMENTS",
  "model": "haiku"
}
```

### Agent Hook
Spawns a subagent for verification. For complex checks.

```json
{
  "type": "agent",
  "prompt": "Verify this change follows our conventions: $ARGUMENTS"
}
```

## Hook Events

### Blocking Events (can prevent actions)

| Event | Matches on | Use for |
|-------|-----------|---------|
| `PreToolUse` | Tool name (`Bash`, `Edit`, `Write`, ...) | Validate/rewrite before tool runs |
| `PermissionRequest` | Tool name | Auto-allow or deny permissions |
| `UserPromptSubmit` | — | Validate/enrich user prompts |
| `Stop` | — | Prevent premature session end |
| `SubagentStop` | — | Prevent premature subagent end |

### Non-Blocking Events (observe only)

| Event | Matches on | Use for |
|-------|-----------|---------|
| `PostToolUse` | Tool name | Lint, validate, log after tool runs |
| `SessionStart` | `startup`, `resume`, `clear`, `compact` | Inject context, set env vars |
| `SessionEnd` | — | Cleanup, final checks |
| `SubagentStart` | — | Log agent spawns |
| `SubagentStop` | — | Log agent results |
| `Notification` | — | External notifications |

## Hook Writing Process

### 1. Identify the Trigger

What event should fire the hook? Map your need:

```
"Validate before X runs"     → PreToolUse (matcher: tool name)
"Check after X completes"    → PostToolUse (matcher: tool name)
"Inject context at startup"  → SessionStart
"Cleanup on exit"            → SessionEnd / Stop
"Rewrite commands"           → PreToolUse (matcher: "Bash")
"Auto-allow safe tools"      → PermissionRequest
```

### 2. Define the Matcher

Regex pattern on tool name (for tool events) or event source:

```json
{
  "matcher": "Bash",           // exact tool name
  "matcher": "Edit|Write",     // multiple tools
  "matcher": "mcp__.*",        // all MCP tools
  "matcher": "",               // match everything
}
```

### 3. Write the Script

**Structure every command hook the same way:**

```bash
#!/bin/bash
set -euo pipefail

# 1. Read input
INPUT=$(cat -)

# 2. Extract fields
TOOL_NAME=$(echo "$INPUT" | jq -r '.tool_name // empty')
SESSION_ID=$(echo "$INPUT" | jq -r '.session_id // empty')

# 3. Logic
# ...

# 4. Output (JSON to stdout, errors to stderr)
echo '{"hookSpecificOutput": {...}}'
exit 0
```

**Dependencies:** Always use `jq` for JSON parsing (per rule jq.md — never spawn python for JSON).

### 4. Choose Exit Code Behavior

| Exit code | Meaning |
|-----------|---------|
| `0` | Success — parse stdout for JSON output |
| `2` | Block — stderr fed back as error message |
| Other | Non-blocking error — stderr shown in verbose mode |

**Or use JSON output** (exit 0 + JSON to stdout) for finer control:

```json
{
  "hookSpecificOutput": {
    "hookEventName": "PreToolUse",
    "permissionDecision": "allow",
    "permissionDecisionReason": "Auto-approved: safe read operation"
  }
}
```

### 5. Configure in settings.json

```json
{
  "hooks": {
    "PreToolUse": [
      {
        "matcher": "Bash",
        "hooks": [
          {
            "type": "command",
            "command": "~/.claude/hooks/my-hook.sh"
          }
        ]
      }
    ]
  }
}
```

### 6. Test

- Run Claude Code with verbose mode to see hook output
- Test exit code 0 (allow), exit code 2 (block), and error cases
- Verify JSON output is valid with `echo '{}' | jq .`
- Test with the specific tool/event the hook targets

## Settings.json Structure

```json
{
  "hooks": {
    "<EventName>": [
      {
        "matcher": "<regex>",
        "hooks": [
          {
            "type": "command",
            "command": "<path>",
            "timeout": 600
          }
        ]
      }
    ]
  }
}
```

**Settings locations (priority order):**

| Location | Scope |
|----------|-------|
| `.claude/settings.local.json` | Project, personal (gitignored) |
| `.claude/settings.json` | Project, shared (committed) |
| `~/.claude/settings.json` | User, all projects |
| Managed policy | Organization-wide |

## PreToolUse Decision Precedence

When multiple PreToolUse hooks return different decisions:

```
deny > defer > ask > allow
```

Most restrictive wins.

## Anti-Patterns

### ❌ Hook That Should Be a Rule
```json
{"command": "echo 'Remember to use 2-space indentation' >&2"}
```
**Why bad:** This is advisory guidance. Make it a rule instead.

### ❌ Blocking Hook Without Useful Error
```bash
echo "Denied" >&2
exit 2
```
**Why bad:** Claude gets "Denied" with no context. Always explain what went wrong and how to fix it.

### ❌ Hook That Swallows Errors
```bash
my_command 2>/dev/null || true
```
**Why bad:** Silent failures hide problems. Log errors to stderr, exit cleanly.

### ❌ Slow Blocking Hook
A PreToolUse hook that takes 30+ seconds blocks every tool call. Keep blocking hooks fast (<1s). Use `async: true` for slow non-blocking work.

### ❌ Hook That Duplicates a Rule
If the same constraint exists as both a rule and a hook, they'll drift. Pick one:
- Hook if it MUST be enforced deterministically
- Rule if it's guidance Claude should internalize

### ❌ Python for JSON Parsing
```bash
python3 -c "import json; ..."
```
**Why bad:** Use `jq` (per rule jq.md). Faster, lighter, no interpreter startup.

## Quality Checklist

- [ ] Correct event type for the trigger
- [ ] Matcher regex is precise (not overly broad)
- [ ] Script reads stdin JSON with `jq`
- [ ] Exit codes are intentional (0 = success, 2 = block)
- [ ] stderr messages are actionable (not just "error")
- [ ] JSON output is valid (test with `jq .`)
- [ ] Blocking hooks are fast (<1s)
- [ ] Non-blocking work uses `async: true`
- [ ] Script is executable (`chmod +x`)
- [ ] Path in settings.json is correct (use `~/.claude/hooks/` or `$CLAUDE_PROJECT_DIR`)
- [ ] No duplicate enforcement with existing rules
- [ ] Tested with actual tool calls in Claude Code
