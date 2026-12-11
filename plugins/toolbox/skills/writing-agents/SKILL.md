---
name: writing-agents
description: writing agents, create agent, new agent, update agent. Create/update agent definitions with clear role boundaries, responsibilities, and collaboration contracts.
---

# Writing Agents

## Overview

**An agent file defines a role, not a workflow.**

An agent is an identity with a mission, boundaries, and collaboration contracts. It says *who does what* and *where responsibility starts and stops*. If the content describes step-by-step procedures, it belongs in a skill. If it defines constraints, it belongs in a rule.

**Core principle:** Two agents should never own the same responsibility. If ownership is ambiguous, the agent files are wrong.

**Official guidance:** For Anthropic's agent design patterns (orchestration, delegation, context engineering, tool design), see the official docs: https://code.claude.com/docs/en/sub-agents

## When to Use

Use this skill when:

- a new role is needed for a workflow or flow
- an existing role is too broad, ambiguous, or overlapping
- handoff ownership is unclear between agents
- a flow requires explicit agent contracts

Do NOT use for:

- global policy → use writing-rules
- step-by-step procedures → use writing-skills
- orchestration documents → use writing-flows
- one-shot task instructions (just write them inline)

## Agent Types

### Executor
Performs concrete work within a bounded domain.
Examples: code-reviewer, test-runner, deployment-agent.

### Coordinator
Routes work between executors, tracks progress, enforces sequence.
Examples: lead-agent, triage-agent, flow-orchestrator.

### Specialist
Deep expertise in a narrow domain, consulted by others.
Examples: security-reviewer, accessibility-auditor, database-specialist.

## Agent Writing Process

### 1. Define the Mission

One sentence. If you need two, the agent is too broad — split it.

```markdown
# ❌ BAD: Two missions bundled
## Mission
Review code quality and deploy to staging.

# ✅ GOOD: Single clear mission
## Mission
Review code for correctness, security, and style compliance.
```

### 2. Define Ownership Boundaries

The most critical section. Every agent must answer:
- **What do I own?** (Responsibilities)
- **What do I NOT own?** (Non-Responsibilities)

```markdown
# ❌ BAD: No non-responsibilities — will expand scope
## Responsibilities
- Review PRs
- Run tests
- Fix failing tests
- Deploy to staging

# ✅ GOOD: Clear boundary
## Responsibilities
- Review PRs for correctness and style
- Flag security concerns

## Non-Responsibilities
- Running tests (owned by test-runner agent)
- Fixing code (owned by implementing agent)
- Deployment (owned by deploy agent)
```

**Rule of thumb:** If an agent's responsibilities list keeps growing, it needs splitting.

### 3. Define Interfaces

Specify what the agent receives, what it produces, and the format.

```markdown
## Inputs
- PR diff (from implementing agent)
- Relevant rule files (from workspace)

## Outputs
- Review verdict: approve | request-changes | escalate
- List of findings with severity and location
```

Concrete types prevent ambiguity. "Reviews code" is vague. "Produces a verdict with findings" is testable.

### 4. Define Dependencies

List required rules, skills, and tools — reference, never duplicate.

```markdown
## Dependencies
### Rules
- writing-style (tone and formatting constraints)
- security-policy (vulnerability thresholds)

### Skills
- requesting-code-review (review process)

### Tools
- gh CLI (PR interaction)
```

### 5. Define Collaboration Contract

The contract answers three questions:
- **When do I escalate?** (Something outside my scope)
- **When do I hand off?** (My work is done, someone else continues)
- **When do I stop?** (Mission complete or blocked)

```markdown
## Collaboration
### Handoffs
- After review: hand verdict to implementing agent
- If security finding critical: hand to security-reviewer

### Escalation
- Conflicting requirements between rules → escalate to lead
- Review scope unclear → ask requesting agent for clarification

### Completion
- Stop after delivering verdict
- Do NOT begin fixing issues found during review
```

### 6. Verify Role Isolation

Check existing agents for overlap:

```bash
ls .claude/agents/ .agents/
```

If two agents share >30% of their responsibilities, one of them is wrong. Either merge or sharpen the boundary.

## Agent Template

```md
# <Agent Name>

## Mission
One sentence defining the role.

## Responsibilities
- Concrete, bounded actions this agent owns

## Non-Responsibilities
- Explicitly excluded actions (with owner reference)

## Inputs
- What the agent receives and from whom

## Outputs
- What the agent produces and in what format

## Dependencies
### Rules
- Referenced rule files that constrain this agent

### Skills
- Skills this agent uses (not duplicates)

### Tools
- CLI tools, MCPs, or external systems

## Collaboration
### Handoffs
- When and to whom this agent passes work

### Escalation
- Conditions that require human or lead intervention

### Completion
- When this agent considers its mission done
```

## Claude Search Optimization

### Description Field

```yaml
# ❌ BAD: Describes process
description: Defines mission, writes responsibilities, and creates collaboration contracts for agents

# ✅ GOOD: Triggering conditions only
description: writing agents, create agent, new agent, update agent. Create/update agent definitions with clear role boundaries, responsibilities, and collaboration contracts.
```

### Keyword Coverage

- "agent", "role", "mission", "responsibilities"
- "handoff", "escalation", "collaboration", "contract"
- "boundary", "ownership", "isolation"
- "executor", "coordinator", "specialist"

## Anti-Patterns

### ❌ Agent as Procedure
```markdown
## Responsibilities
1. First, read the PR diff
2. Then check against style guide
3. Then run security scan
4. Then write findings
5. Finally, post review comment
```
**Why bad:** This is a workflow. The agent should say "Review PRs for correctness and style" — the *how* belongs in a skill.

### ❌ God Agent
```markdown
## Mission
Manage the entire development lifecycle from planning to deployment.
```
**Why bad:** No meaningful boundary. Split into planner, implementer, reviewer, deployer.

### ❌ Overlapping Agents
Agent A: "Ensure code quality." Agent B: "Review code for bugs and style."
**Why bad:** Both claim code quality. One will be ignored. Merge or split by concern (e.g., correctness vs style).

### ❌ Missing Non-Responsibilities
An agent without a Non-Responsibilities section will gradually absorb adjacent work. Always define the negative space.

### ❌ Duplicated Rule Content
```markdown
## Constraints
- MUST use wikilinks for internal references
- MUST NOT delete notes
```
**Why bad:** These are rules, not agent properties. Reference the rule file instead.

## Quality Checklist

- [ ] Mission is one sentence
- [ ] Responsibilities are concrete and bounded
- [ ] Non-Responsibilities section exists with owner references
- [ ] Inputs and Outputs have concrete types/formats
- [ ] Dependencies reference artifacts, never duplicate them
- [ ] Collaboration contract covers handoffs, escalation, and completion
- [ ] No overlap with existing agents (verified by inspection)
- [ ] No procedural content (belongs in skills)
- [ ] No constraint content (belongs in rules)
- [ ] Agent name is role-descriptive: `code-reviewer` not `agent-2`