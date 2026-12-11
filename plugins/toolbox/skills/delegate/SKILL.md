---
name: delegate
description: Hand one precise topic to a PARALLEL agent (scoped handoff with collision map) while the current session keeps working on its own task. Use when the user says "delegate X", "handoff X for another agent", "have another session work on X in parallel".
argument-hint: "The topic to delegate (e.g. 'frontend CI', 'split the env/ folder')"
---

Write a delegation document so a **parallel** agent takes ONE precise topic while the current
session **keeps going** (unlike a classic `/handoff`, where the session stops).

## Steps

1. **Frame the topic** from the arguments. If it is ambiguous or coupled to the work in
   progress, ask ONE clarifying question before writing.

2. **Compute the collision surface** (the key step): list what the current session
   actively OWNS:
   - repos and **branches** being modified (and local working dirs, e.g. `/tmp/...`)
   - sensitive shared files (a shared templates repo, the main branch, tracking files such as `docs/*.csv`)
   - pipelines/builds being watched, scheduled wakeups, deployments in progress

   Then define what the delegate **may** touch and what it must **NOT** touch.

3. **Write the doc** in the OS temp directory (`/tmp/handoff-<slug>.md`), NOT in the
   workspace. Structure:
   - **Header**: date, "PARALLEL agent", scope in one sentence, a reminder that the main
     session runs at the same time.
   - **Anti-collision**: separate clones required (never reuse the main session's working
     dirs), list of forbidden files/branches, protocol for shared resources (tracking CSV:
     re-read the file right before appending to get the next T-NNN/B-NNN number; shared
     repos: `git pull` before committing; additive files only on shared branches).
   - **Scope**: the topic, its exact state, the concrete next steps (numbered).
   - **Context**: references by path/URL (plans, design docs, ADRs, commits). Do NOT
     duplicate their content.
   - **Known pitfalls** relevant to THIS scope only.
   - **Suggested skills**: the skills the delegate should invoke.
   - **Required user actions**, if any (tokens, settings UI, approvals).

4. **Redaction**: no key, API token, password or PII in the doc.

5. **Current session side**: tell the user the doc path and the split of territories in
   2 lines ("them: X; me: Y"), and STOP touching the delegated scope in this session (if a
   need arises on it, flag it to the user instead of stepping in).
