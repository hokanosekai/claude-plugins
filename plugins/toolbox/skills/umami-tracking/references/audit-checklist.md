# Audit method: site to tracking plan

Read `events.md` for naming and limits, `insights.md` for what each report needs.

## 1. Context

- Umami version of the target instance (feature gates, see SKILL.md). Cloud or self-hosted, PostgreSQL only from 3.0.
- Existing tracker: where loaded, which `data-*`, duplicated by GTM or a plugin, behind a proxy?
- Stack and routing (static, SPA, SSR, hash routes): `frameworks.md`.
- Audience facts that change the plan: logged-in users, paid traffic, newsletters, multiple domains or subdomains, EU privacy constraints.

## 2. Inventory

List pages and user goals. For each page type: purpose, primary call to action, what a successful visit looks like.

Look for conversion actions (grep the templates for `href`, `button`, `form`, `onclick`, copy buttons):

| Candidate | Typical event |
|---|---|
| Downloads (files, installers, store badges) | `download-click` + `file` |
| Install or code command copied | `install-copy` + `command` |
| Primary and secondary CTAs | `cta-click` + `location`, `label` |
| Outbound to repo, store, docs, socials | `outbound-click` + `host` |
| Forms: contact, newsletter, signup, login | `form-submit` + `form` |
| Pricing: plan select, checkout start, purchase | `plan-select` + `plan`, `purchase` + `revenue`, `currency` |
| Language or theme switch | `language-switch` + `to`, `theme-switch` + `to` |
| Search | `search-submit` (count only, never the query text unless low cardinality and non-personal) |
| Video, tabs, accordions, key interactions | `video-play`, `tab-switch` + `tab` |
| Errors visible to users (404, failed submit) | `captureException` or `form-error` + `form` |

Prefer a unique URL (thank-you page) as a conversion when one exists: a pageview needs no code. Otherwise add an event.

## 3. Map to a plan

For each item decide: pageview, event, or feature. Merge near-duplicates into one event with a prop. Cap props to what a report will actually use. Check each name against the rules (kebab-case, 50 chars, no leading `= + - @`).

Decide the analysis to configure:

- **Funnels**: the main conversion path, 3 to 5 steps (page, event, event). Set a window (minutes). Use strict order (3.5.1) only if steps must be consecutive.
- **Goals**: one per key conversion (URL or event).
- **Journey**: from entry page to goal, to see actual paths.
- **Attribution**: conversion event plus campaign links with UTMs (`insights.md` tagging table).
- **Revenue**: only if there are payments, with `revenue` and `currency`.
- **Segments and cohorts**: e.g. mobile only, visitors who downloaded.
- **Retention**: only if there is a stable ID or a short horizon (monthly salt rotation).
- **Boards or share URL**: who needs a dashboard.

## 4. Tracker config check

- `data-performance="true"` for Web Vitals (3.1+). `data-errors="true"` with `data-release` and `data-environment` (3.5+).
- `data-domains` lists every production hostname (apex and `www`), so dev and staging do not pollute.
- `data-exclude-search`: only if URLs carry sensitive query strings and you do not need UTMs. If both, use `data-before-send` to strip the sensitive keys and keep `utm_*`.
- `data-before-send` to drop admin or private pages and scrub PII from `url` and `data`.
- Replay and heatmaps: enable only with masking (`strict` or `blockSelector`) on pages with personal data. CSP `frame-ancestors` for heatmap preview.
- Ad blockers: proxy through the site's own domain if the audience is technical (`features.md`).
- A/B tests: `data-tag` per variant.

## 5. Privacy check

- No PII, emails, tokens, free text in event props, `url`, titles or distinct IDs. Check that URLs do not embed emails or tokens (reset links, magic links, order IDs).
- Distinct IDs: internal ID or SHA-256 hash, max 50 chars. Only identify logged-in users if the analysis needs it.
- `data-do-not-track` is optional and is not a consent mechanism. Check legal basis for the jurisdiction (cookieless does not by itself decide it).
- Shared dashboards expose only what is in the data: review before sharing.
- Own visits: `localStorage['umami.disabled']`, `IGNORE_IP`.

## 6. Output: tracking plan

Produce this, nothing vaguer.

### Tracker config

The exact script tag with all attributes, and where it goes in the repo.

### Events

| Event | Trigger (selector or code location) | Props (name: type) | Feeds |
|---|---|---|---|
| `download-click` | `a[href$=".zip"]` on `/download` | `file: string` | Goal, funnel step 2, Events |
| `purchase` | Server webhook or success handler | `revenue: number`, `currency: string` | Revenue, Attribution |

Mark each as HTML attribute (strings only) or JS call (typed). Note any event needing server-side send.

### Reports to configure in the UI

| Report | Config |
|---|---|
| Funnel "Download" | `/` page, event `download-click`, window 60 |
| Goal | event `download-click` |
| Attribution | last-click, event `download-click` |

### Open questions and tests

List unverified behaviours that apply (hash routing, Astro, goal URL matching, `data-umami-event` listener conflicts) and how to test each.

### Verification steps

Per event: trigger, expected request payload, expected view in the UI (see the checklist in `frameworks.md`).
