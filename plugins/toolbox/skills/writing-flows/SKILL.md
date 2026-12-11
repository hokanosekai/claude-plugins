---
name: writing-flows
description: writing flows, new flow, create flow, multi-artifact. Multi-artifact orchestration from problem description. Routes to correct writing-* skill per artifact type.
---

# Writing Flows

## Overview

**A flow is a mission-level orchestration document, not a new execution primitive.**

A flow sits above rules, skills, agents, hooks, and tools. It references them as dependencies and explains how they combine to reach a concrete outcome.

**Core principle:** A flow coordinates — it does not embed. If you find yourself writing procedural steps that belong in a skill or constraints that belong in a rule, stop and reference instead.

**This skill is also the entry point for bootstrapping automation.** When the user describes a need ("I want X to happen"), this skill helps decide which artifacts to create and orchestrates their creation via the writing-* skills.

## When to Use

Use this skill when:

- the user describes a need that may require multiple artifact types
- orchestration order, handoffs, and actor assignment matter
- a final flow document must be generated as a deliverable
- the user explicitly asks for a complete workflow package
- the user says "I want to automate X", "create a workflow for X", "I need X to happen when Y"

Do NOT use for:

- writing only one rule → use writing-rules
- writing only one agent → use writing-agents
- writing only one skill → use writing-skills
- writing only one hook → use writing-hooks
- simple linear tasks with no handoffs or multi-actor coordination

## Core Model

```
Hooks     → deterministic automation (MUST happen every time, no exceptions)
Rules     → stable constraints (what MUST/MUST NOT happen, advisory)
Skills    → reusable procedures (how to do it, on-demand)
Agents    → execution roles (who does what)
Flows     → orchestration (in what order, with what handoffs)
```

A flow never replaces any of the above. It references them.

## Decision Tree — What to Create

When the user describes a need, classify it before creating anything:

```
The need is...

  "It MUST happen EVERY TIME, no exceptions, deterministically"
    → Hook
    → Delegate to: writing-hooks

  "It's a constraint that won't change in 6 months"
    → Rule
    → Delegate to: writing-rules

  "It's a procedure I run when I need it"
    → Skill
    → Delegate to: writing-skills

  "It's an execution role with clear boundaries"
    → Agent
    → Delegate to: writing-agents

  "It combines multiple of the above"
    → Flow (this skill orchestrates creation of each piece)

  "I'm not sure"
    → Ask the user: "Should this always happen automatically (hook),
      be a guideline Claude follows (rule), or a procedure you
      trigger when needed (skill)?"
```

**Test for hooks vs rules:** Can Claude rationalize skipping it? If yes → rule. If no, it must happen → hook.

**Test for rules vs skills:** Will this still be true in 6 months? If yes → rule. If it's procedural → skill.

## Required Dependencies

This skill delegates to specialized writing skills:

- **writing-rules** — for constraint artifacts
- **writing-agents** — for role artifacts
- **writing-skills** — for procedure artifacts
- **writing-hooks** — for deterministic automation artifacts

If one is unavailable, apply the same principles manually and note the fallback.

## Flow Writing Process

### 1. Clarify the Mission

Every flow starts with one question: *What is the success condition?*

```markdown
# ❌ BAD: Vague objective
## Goal
Improve the onboarding experience.

# ✅ GOOD: Measurable success condition
## Goal
New contributors can submit their first PR within 30 minutes of cloning the repo.

## Success Condition
A test contributor completes the flow end-to-end without asking for help.
```

### 2. Inventory Existing Artifacts

Before creating anything, scan for what already exists:

```bash
ls .claude/rules/ .claude/skills/ .claude/agents/ 2>/dev/null
```

Build the artifact matrix:

| Type  | Exists & fits | Exists but incomplete | Missing |
|-------|---------------|-----------------------|---------|
| Hook  | reuse         | update                | create  |
| Rule  | reuse         | update                | create  |
| Skill | reuse         | update                | create  |
| Agent | reuse         | update                | create  |
| Flow  | update        | update                | create  |

**Default to reuse.** Only create when nothing covers the need. Only update when existing coverage is partial.

### 3. Identify Actors and Assign Stages

Break the mission into ordered stages. For each stage, assign:
- **Actor** — which agent (or human) owns this stage
- **Inputs** — what they receive
- **Outputs** — what they produce
- **Dependencies** — rules to obey, skills to use, tools to call

```markdown
## Stages
### Stage 1 - Capture Requirements
- Actor: lead-agent
- Inputs: user prompt, existing context
- Outputs: requirements document
- Skills: requirements-clarity

### Stage 2 - Implement
- Actor: implementer-agent
- Inputs: requirements document
- Outputs: code changes, test results
- Rules: writing-style, security-policy
- Skills: test-driven-development
```

### 4. Define Handoffs

Handoffs are where flows fail. Make them explicit:

```markdown
## Handoffs
- Stage 1 → Stage 2: lead passes requirements doc to implementer
- Stage 2 → Stage 3: implementer passes code + test results to reviewer
- Stage 3 → Stage 2 (loop): reviewer returns findings, implementer fixes
- Stage 3 → Stage 4: reviewer approves, deploy agent takes over
```

Every handoff must name: **from whom**, **to whom**, **what artifact**, and **in what format**.

### 5. Define Failure Modes

Flows that don't plan for failure will fail ungracefully.

```markdown
## Failure Modes
- Requirements ambiguous → escalate to human before Stage 2
- Tests fail after 3 attempts → escalate to lead with findings
- Reviewer and implementer disagree → lead breaks tie
- External dependency unavailable → pause flow, notify human
```

### 6. Produce the Flow Document

Use the template below. Reference — never duplicate.

### 7. Validate Consistency

Final check across all created/updated files:
- Names match between flow references and actual file names
- Agent responsibilities don't overlap
- Rules referenced in the flow actually exist
- Skills referenced in stages actually exist
- Hooks are registered in settings.json and executable

### 8. Verify Artifacts Work

After creating artifacts, test them:
- **Hook:** run it manually, check exit codes and JSON output
- **Rule:** verify it loads with `/memory`, check for conflicts with existing rules
- **Skill:** verify it triggers on the right conditions
- **Flow:** walk through stages mentally — does each handoff make sense?

## Flow Template

```md
# <Flow Title>

## Goal
What this flow achieves.

## Success Condition
How to verify the goal was met.

## Preconditions
What must be true before this flow starts.

## Actors
- <agent-name>: <role in this flow>
- human: <when human involvement is needed>

## Dependencies
### Rules
- <rule-name> — <why referenced>

### Skills
- <skill-name> — <which stage uses it>

### Tools
- <tool-name> — <purpose>

### Related Flows
- <flow-name> — <relationship>

## Inputs
What the flow receives to begin.

## Stages
### Stage 1 - <Name>
- Actor: ...
- Inputs: ...
- Outputs: ...
- Dependencies: ...

### Stage 2 - <Name>
...

## Handoffs
- Stage N → Stage M: <from> passes <artifact> to <to>

## Outputs
What the flow produces when complete.

## Failure Modes
- <condition> → <action>

## References
- <links to related docs, specs, or external resources>
```

## Duplication Rules

**Reference over duplication — always.**

- Rules are cited by name, not recopied
- Skills are cited by name, not recopied
- Agents are named by role, not fully redefined
- Tools are identified by purpose, not documented
- Related flows are linked, not inlined

A short inline summary (one sentence) is acceptable only when the flow would be incomprehensible without it.

## Claude Search Optimization

### Description Field

```yaml
# ❌ BAD: Describes the process
description: Analyzes workspace, builds artifact matrix, delegates to writing-rules/agents/skills, and produces a flow document

# ✅ GOOD: Triggering conditions only
description: Use when a prompt requires orchestrating creation or update of rules, agents, skills, and a final flow artifact from existing workspace context.
```

### Keyword Coverage

- "flow", "orchestration", "mission", "stages"
- "handoff", "actor", "coordination"
- "artifact matrix", "reuse vs create"
- "failure modes", "escalation"

## Anti-Patterns

### ❌ Flow as Mega-Skill
```markdown
## Stage 2 - Implement
1. Read the requirements document
2. Create a feature branch
3. Write tests first
4. Implement minimal code
5. Run tests
6. Fix failures
7. Commit with message format...
```
**Why bad:** This is the TDD skill. The flow should say "Actor: implementer. Skill: test-driven-development." — one line, not a procedure.

### ❌ Flow Without Handoffs
A flow that lists stages without explicit handoffs is just a numbered list. The value of a flow is making transitions visible.

### ❌ Flow Without Failure Modes
"Happy path only" flows break on first unexpected input. Always define at least 2-3 failure modes.

### ❌ God Flow
One flow that covers everything from planning to deployment to monitoring. If a flow has more than 6 stages, consider splitting into sub-flows with references.

### ❌ Embedded Constraints
```markdown
## Rules
- MUST use wikilinks
- MUST NOT delete notes
- MUST archive instead
```
**Why bad:** These are rules. Reference `vault-governance`, don't recopy.

## Quality Checklist

- [ ] Goal and success condition are explicit and measurable
- [ ] Artifact matrix shows reuse/update/create decisions
- [ ] Every stage has an actor, inputs, outputs, and dependencies
- [ ] Every handoff names from, to, artifact, and format
- [ ] Failure modes section exists with at least 2-3 scenarios
- [ ] No procedural content duplicated from skills
- [ ] No constraint content duplicated from rules
- [ ] No agent specs duplicated from agent files
- [ ] All referenced artifacts actually exist (verified)
- [ ] Flow is under 7 stages (split if larger)