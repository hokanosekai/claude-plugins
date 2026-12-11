---
name: writing-rules
description: writing rules, create rule, new rule, update rule. Create/update rule files defining stable constraints, invariants, and governance boundaries.
---

# Writing Rules

## Overview

**A rule is a stable constraint, not a procedure.**

Rules define what MUST or MUST NOT happen — always-on policy that governs behavior regardless of which skill, agent, or flow is active. If the content describes *how* to do something step-by-step, it belongs in a skill.

**Core principle:** Rules should survive refactors. If you rewrite every skill and agent tomorrow, the rules should still apply unchanged.

**Official guidance:** For Anthropic's official rules authoring practices (sizing, specificity, path-scoping, enforcement levels), see the official docs: https://code.claude.com/docs/en/memory

## When to Use

Use this skill when:

- a new global invariant is needed (naming, security, formatting)
- duplicated policy is scattered across multiple files
- an existing boundary is ambiguous or violated
- a flow or agent needs a governance dependency created or updated

Do NOT use for:

- step-by-step procedures → use writing-skills
- role definitions → use writing-agents
- one-off execution plans → use writing-plans
- project-specific config that changes weekly

## Rule Types

### Governance
Non-negotiable constraints enforced across the workspace.
Examples: naming conventions, security policy, archive-over-delete.

### Boundary
Defines what belongs where — separates concerns between artifacts.
Examples: rule vs skill scope, agent ownership boundaries.

### Style
Stable preferences for tone, structure, or formatting.
Examples: writing style, commit message format, documentation conventions.

## Rule Writing Process

### 1. Test for Stability

Ask: *Will this still be true in 6 months?*

```
# ❌ Unstable — belongs in a skill or project config
"Use React 18 for all new components"

# ✅ Stable — governance constraint
"Never delete notes directly; archive instead"
```

If the answer is "maybe not," it's not a rule.

### 2. Check for Overlap

Search existing rules before writing. Common duplication:

```bash
# Find rules that might already cover your constraint
ls .claude/rules/
```

If an existing rule partially covers the constraint, **update it** — don't create a parallel rule.

### 3. Define Scope and Boundary

Every rule must answer two questions:
- **What does this rule govern?** (scope)
- **What does this rule NOT govern?** (boundary)

```markdown
# ❌ BAD: No boundary — will expand into procedural territory
## Scope
All vault operations

# ✅ GOOD: Clear boundary
## Scope
Vault naming and metadata invariants

## Boundary
- In rule: naming format, required frontmatter fields
- In skills: capture/triage/archive procedures (see vault-operations)
```

### 4. Write Constraints

Use RFC-style language: MUST, MUST NOT, SHOULD, MAY.

```markdown
# ❌ BAD: Vague, narrative
Tags should generally be in frontmatter when possible.

# ✅ GOOD: Precise, enforceable
- MUST use frontmatter tags only (no inline tags)
- MUST NOT use spaces in tag names
- SHOULD limit to 5 tags per note
```

Each constraint should be independently verifiable — someone should be able to check compliance without reading surrounding context.

### 5. Link Execution Artifacts

Rules say *what*, skills say *how*. Always reference the skill that implements a rule's constraints.

```markdown
## References
- Capture procedure: skill `vault-operations`
- Naming validation: skill `vault-operations`
```

### 6. Verify Non-Overlap

Final check: does any other rule already own this constraint? If yes, consolidate.

## Rule Template

```md
# <Rule Name>

## Purpose
One sentence: what invariant does this protect?

## Scope
What this rule governs.

## Constraints
- MUST ...
- MUST NOT ...
- SHOULD ...

## Boundary
- In rule: <what stays here>
- In skills/flows: <what is referenced, not duplicated>

## References
- <related skill, flow, or external resource>
```

## Claude Search Optimization

### Description Field

```yaml
# ❌ BAD: Too abstract
description: For writing rules

# ❌ BAD: Describes process instead of trigger
description: Analyzes scope, checks overlap, and writes MUST/MUST NOT constraints

# ✅ GOOD: Triggering conditions only
description: writing rules, create rule, new rule, update rule. Create/update rule files defining stable constraints, invariants, and governance boundaries.
```

### Keyword Coverage

Include terms that signal rule-writing context:
- "constraint", "invariant", "policy", "governance"
- "MUST", "MUST NOT", "boundary"
- "always-on", "non-negotiable"
- "rule file", ".claude/rules"

## Anti-Patterns

### ❌ Procedure Disguised as Rule
```markdown
## Constraints
- MUST run triage every Monday
- MUST process inbox in order: capture, tag, link, archive
```
**Why bad:** This is a workflow. Move to a skill, keep only the invariants.

### ❌ Rule Without Boundary
```markdown
# Vault Governance
## Constraints
- MUST use wikilinks
- MUST archive instead of delete
- MUST run weekly compile on Mondays
- MUST use capture template for new notes
```
**Why bad:** Mixes governance (wikilinks, archive) with procedure (weekly compile, capture template). The rule will grow unbounded.

### ❌ Duplicate Constraint
Two rules both say "no inline tags" — one in `vault-governance.md`, another in `note-formatting.md`. Agents will follow one and ignore the other. Consolidate.

### ❌ Aspirational Rule
```markdown
- SHOULD eventually migrate to TypeScript
```
**Why bad:** Not enforceable, not stable. Either it's a constraint now or it's a project note.

## Quality Checklist

- [ ] Passes stability test (true in 6 months?)
- [ ] No overlap with existing rules
- [ ] Explicit scope and boundary sections
- [ ] Constraints use RFC-style language (MUST/MUST NOT/SHOULD)
- [ ] Each constraint is independently verifiable
- [ ] Procedural content referenced via skills, not embedded
- [ ] File is under 60 lines (excluding comments)
- [ ] Rule name is descriptive: `vault-governance` not `rules-v2`