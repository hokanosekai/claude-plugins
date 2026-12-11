---
name: code-audit
description: "audit, code audit, security audit, audit code, full audit. 6-phase structured code audit: recon, custom rules, SAST, triage, exploit, report. Also triggers on /code-audit, /audit."
---

# Code Audit

Structured audit of a project, from reconnaissance to the final report.

## Arguments

```
$0 = action : full | status | phase <name>
$1 = phase  : recon | custom-rules | sast-scan | triage | exploit | report
```

- `full`: run the 6 phases in sequence
- `status`: show current progress
- `phase <name>`: run one specific phase

---

## Findings store

Findings live in one of two places, picked at Init:

- **weaudit** (preferred when `weaudit-cli` is on `PATH`): a `.vscode/*.weaudit` file, edited only through `weaudit-cli` (`init`, `add`, `resolve`, `update`). Findings show up in the VS Code weAudit extension.
- **JSON fallback** (no `weaudit-cli`): `.audit/findings.json`, edited with `jq`. An array of objects:

```json
{
  "id": "F-01",
  "label": "sqli-raw-query",
  "file": "src/db.js",
  "startLine": 42,
  "endLine": 44,
  "severity": "high",
  "description": "<rule message>",
  "cwe": "CWE-89",
  "status": "pending",
  "poc": null
}
```

`status` is `pending`, `tp` or `fp`. Wherever a phase below says "add / resolve / update a finding", use the matching `weaudit-cli` command, or the equivalent `jq` edit on `.audit/findings.json` in fallback mode. Never edit a `.weaudit` file by hand.

---

## Init

On first run (any action except `status`):

1. Create `.audit/` if missing
2. Create `.audit/rules/` and `.audit/pocs/`
3. Add `.audit/` to `.gitignore` if not already there
4. Create `.audit/.progress.json`:

```json
{
  "project": "<current folder name>",
  "started": "YYYY-MM-DD",
  "store": "weaudit | json",
  "phases": {
    "recon": null,
    "custom-rules": null,
    "sast-scan": null,
    "triage": null,
    "exploit": null,
    "report": null
  }
}
```

5. Pick the store. If `weaudit-cli` is available, look for a weaudit file in `.vscode/*.weaudit` (glob); if none, create it with `weaudit-cli init` using the username from `git config user.name`, falling back to `"auditor"`, and set `store` to `weaudit`. If `weaudit-cli` is not available, create an empty `.audit/findings.json` (`[]`), set `store` to `json` and tell the user once that findings go to `.audit/findings.json`.

---

## Phases

### Phase 1: recon

Auto-detect the stack. Look in the project for:

| File | Stack |
|------|-------|
| `package.json` | Node.js (read for the framework: express, fastify, koa, nest, etc.) |
| `composer.json` | PHP (read for the framework: slim, laravel, symfony, etc.) |
| `requirements.txt` / `pyproject.toml` | Python (django, flask, fastapi, etc.) |
| `Cargo.toml` | Rust |
| `go.mod` | Go |
| `Gemfile` | Ruby |
| `pom.xml` / `build.gradle` | Java |
| `Dockerfile` | Container (note the base image) |
| `Makefile` | Build system |

Map the project structure:

- **Entry points**: main file, `main()`, `app.listen()`, route definitions
- **Routes / controllers**: exposed endpoints, HTTP methods
- **Middleware**: auth, validation, rate limiting, CORS
- **Models / ORM**: DB access, queries
- **Sources** (user input): `req.body`, `req.params`, `req.query`, `req.headers`, `req.cookies`, `request.POST`, `$_GET`, `$_POST`, file uploads, DB reads (second-order)
- **Sinks** (dangerous functions): `exec`, `eval`, `system`, `query`, `raw`, `file_get_contents`, `open`, `compile`, `deserialize`, `innerHTML`, `dangerouslySetInnerHTML`, `render`, `template`, `serialize`, `unserialize`, `pickle.loads`, `yaml.load`

Output: `.audit/recon.md`

```markdown
# Recon: <project-name>

## Stack
- Language: <lang>
- Framework: <framework> <version>
- Dependencies: <count> (notable: <security-relevant deps>)

## Entry Points
- <file>:<line>: <description>

## Routes
| Method | Path | Handler | Auth |
|--------|------|---------|------|
| GET | /api/users | controllers/user.js:42 | jwt |

## Sources
- req.body: <locations>
- req.params: <locations>

## Sinks
- exec(): <file>:<line>
- query(): <file>:<line>

## Attack Surface Summary
<2-3 sentences: exposed surface, hot spots, missing controls>
```

Mark the phase done in `.progress.json`.

---

### Phase 2: custom-rules

Prerequisite: phase `recon` done.

Read `.audit/recon.md`. For each source-to-sink pattern found, write targeted semgrep rules.

One file per vuln category in `.audit/rules/`:

| File | Target |
|------|--------|
| `sqli.yml` | SQL injection (raw queries, string concatenation in queries) |
| `ssti.yml` | Server-side template injection (render with user input) |
| `ssrf.yml` | Server-side request forgery (HTTP requests with a controlled URL) |
| `path-traversal.yml` | Path traversal (file operations with user input) |
| `rce.yml` | Remote code execution (exec, eval, system with user input) |
| `auth.yml` | Auth bypass, missing auth checks, hardcoded secrets |
| `deserialization.yml` | Unsafe deserialization |
| `xss.yml` | Cross-site scripting (unescaped output) |

Adapt the patterns to the detected framework:

- **Express**: `req.body`, `req.params`, `req.query`, `req.headers`
- **Slim (PHP)**: `$request->getQueryParams()`, `$request->getParsedBody()`
- **Django**: `request.POST`, `request.GET`, `request.data`
- **Flask**: `request.args`, `request.form`, `request.json`
- **FastAPI**: annotated function parameters

Standard semgrep format:

```yaml
rules:
  - id: <framework>-<vuln-type>-<specifics>
    patterns:
      - pattern: |
          ...
    message: |
      <clear description of the risk>
    severity: ERROR | WARNING
    languages:
      - <lang>
    metadata:
      cwe: CWE-XXX
      category: security
```

Only create the rule files relevant to the detected stack: no PHP rules on a Node project.

Mark the phase done in `.progress.json`.

---

### Phase 3: sast-scan

Prerequisite: phase `custom-rules` done.

Run semgrep in a single pass with two configs:

```bash
semgrep scan --config p/<stack-ruleset> --config .audit/rules/ --json -o .audit/semgrep-results.json
```

Community rulesets by stack:

| Stack | Ruleset |
|-------|---------|
| Node.js | `p/nodejs` |
| PHP | `p/php` |
| Python | `p/python`, `p/django`, `p/flask` |
| Go | `p/golang` |
| Java | `p/java` |
| Ruby | `p/ruby` |

Parse the JSON output. For each finding:

1. Extract: `check_id`, `path`, `start.line`, `end.line`, `extra.message`, `extra.severity`, `extra.metadata.cwe`
2. Check whether the finding already exists in the store (same file + same line + same rule), skip duplicates
3. Add it to the store with:
   - label: `<check_id short>`
   - file + line range
   - severity from semgrep (`ERROR` -> high, `WARNING` -> medium, `INFO` -> low)
   - description: the rule message
   - CWE when present in the metadata

Summary shown:

```
SAST scan done.
  semgrep results: <total> findings
  Added to the store: <new> (deduplicated: <skipped>)
  By severity: <critical> critical, <high> high, <medium> medium, <low> low
```

Mark the phase done in `.progress.json`.

---

### Phase 4: triage

Prerequisite: phase `sast-scan` done.

Ask for the mode at launch:

```
Triage mode?
  1. Interactive: we go through each finding together
  2. Autonomous: I propose verdicts, you validate in batch
```

#### Interactive mode

For each finding in the store (sorted by decreasing severity):

1. Show the finding: label, file, line, severity, description
2. Read the source around it (10 lines before/after)
3. Explain the context: is the data user-controlled? Is there upstream sanitization? Is the sink really dangerous in this context?
4. Ask: `TP / FP / Skip ?`

- **TP**: keep it, update severity/description if needed
- **FP**: mark it resolved (`weaudit-cli resolve`, or `status: "fp"` in the JSON store)
- **Skip**: move on, come back later

#### Autonomous mode

1. Analyze all findings in batch
2. For each finding, read the source and trace the data flow from source to sink
3. Propose a verdict with a confidence level:

```
Autonomous triage: <N> findings

F-01  sqli-raw-query  src/db.js:42      TP (high confidence)
      -> req.body.id injected into an SQL template string without sanitization
F-02  xss-render      views/user.ejs:8  FP (high confidence)
      -> variable escaped by the template engine by default
F-03  ssrf-fetch      lib/proxy.js:15   TP (medium confidence)
      -> URL partly controlled, but a scheme check is present

Validate? [Yes / Edit F-XX / Review all]
```

Apply the validated verdicts to the store.

Mark the phase done in `.progress.json`.

---

### Phase 5: exploit

Prerequisite: phase `triage` done.

For each remaining TP finding in the store:

1. Analyze the exploitation path: source, transformations, sink
2. Generate an executable PoC in `.audit/pocs/`

Naming: `poc-<label-slug>.sh` (curl/bash) or `poc-<label-slug>.py` (complex flows).

PoC structure:

```bash
#!/usr/bin/env bash
# PoC: <finding label>
# Vuln: <CWE + short description>
# Target: <file>:<line>
# Prerequisites: <app running on localhost:XXXX, auth token, etc.>

# Exploit
curl -X POST http://localhost:3000/api/endpoint \
  -H "Content-Type: application/json" \
  -d '{"param": "malicious_payload"}'

# Expected: <what happens if vulnerable: error message, data leak, RCE, etc.>
```

Make it executable: `chmod +x`.

Update the finding in the store with a reference to the PoC (`weaudit-cli update`, or the `poc` field in the JSON store).

Summary:

```
PoCs generated: <N>
  poc-sqli-raw-query.sh: SQL injection via /api/search
  poc-ssti-render.py: SSTI via template name parameter
```

Mark the phase done in `.progress.json`.

---

### Phase 6: report

Prerequisite: phase `exploit` done.

Generate `.audit/report.md`:

```markdown
# Code Audit Report: <project-name>

## Meta
- **Date**: YYYY-MM-DD
- **Auditor**: <git user.name>
- **Scope**: <project root, commit hash>
- **Tools**: semgrep, weaudit-cli (when used), custom rules
- **Commit**: <git rev-parse HEAD>

## Executive Summary

<total> findings identified, <TPs> confirmed after triage.
Breakdown: <N> critical, <N> high, <N> medium, <N> low.

<2-3 sentences on the main risks: direct, no fluff.>

## Attack Surface

<Condensed summary of recon.md: entry points, sources, sinks, hot spots.>

## Findings

### F-01: <title>
- **Severity**: Critical | High | Medium | Low
- **CWE**: CWE-XXX
- **Location**: `file:line`
- **Description**: <what the vuln is, why it is exploitable, data flow>
- **Exploit**: `.audit/pocs/poc-<slug>.sh`, <inline summary of the exploit>
- **Recommendation**:
  - Short term: <immediate fix>
  - Long term: <structural fix>

### F-02: ...

## Methodology

1. **Recon**: stack detection, source/sink mapping
2. **Custom rules**: semgrep rules targeted at the detected framework
3. **SAST scan**: semgrep (community + custom rules)
4. **Triage**: TP/FP validation of each finding
5. **Exploit**: executable PoC for each TP
6. **Report**: this document
```

Mark the phase done in `.progress.json`.

Final summary:

```
Audit done: <project-name>
  Report: .audit/report.md
  Findings: <N> confirmed (<critical> critical, <high> high, <medium> medium, <low> low)
  PoCs: .audit/pocs/ (<N> scripts)
  Findings store: .vscode/<user>.weaudit or .audit/findings.json
```

---

## `/audit status`

Read `.audit/.progress.json`. Show:

```
Audit: <project-name> (started YYYY-MM-DD)

Phases:
  [x] recon         (YYYY-MM-DD)
  [x] custom-rules  (YYYY-MM-DD)
  [x] sast-scan     (YYYY-MM-DD)
  [ ] triage
  [ ] exploit
  [ ] report

Findings: <N> total, <N> TP, <N> FP, <N> pending
```

If `.audit/` does not exist: `No audit in progress in this project.`

---

## Idempotence

Each phase checks `.progress.json` before running:

- If the phase is already done: `Phase <name> already done (YYYY-MM-DD). Run again? [Yes / No]`
- If a previous phase is missing: `Phase <prerequisite> required. Run it first? [Yes / No]`
- Re-running a phase does not duplicate findings (dedup by file + line + rule)

---

## Style

- Direct. Results first, explanations on request.
- Reply in the user's language; technical terms stay in English.
- Do not rephrase semgrep findings: quote the rule message as is.
- Confirm briefly after each phase.

---

## Dependencies

### Tools (CLI)
- `semgrep`: SAST scanner (required)
- `jq`: JSON parsing (required for the JSON findings store)
- `git`: commit hash, user.name
- `weaudit-cli`: optional. Edits the `.weaudit` file used by the VS Code weAudit extension. Without it, findings are kept in `.audit/findings.json`.

### Skills
- `semgrep`: reference for rule syntax if needed (optional)
- `semgrep-rule-creator`: can be invoked for complex rules (optional)
