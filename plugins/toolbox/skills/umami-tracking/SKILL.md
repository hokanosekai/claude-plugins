---
name: umami-tracking
description: >-
  This skill should be used to audit a website for web analytics and to instrument it with Umami:
  "umami", "analytics", "track events", "tracking plan", "instrument site", "web analytics",
  "funnel", "conversion tracking", "what should I track", "add umami", "umami events",
  "web vitals", "heatmap", "A/B tag", "UTM". Covers the tracker, events, reports and the
  site-to-tracking-plan method for Umami 3.x (self-hosted or cloud).
---

# umami-tracking

Umami 3.x measurement: what it can track, how to wire it, what each report needs, and how to go from a site to a tracking plan.

Facts come from docs.umami.is and the Umami source, checked against v3.5.1 (2026-12-02). Anything marked "unverified" was not confirmed: test it on the target instance.

## Modes

1. **Audit**: read the site, decide what to track, output a tracking plan (events, props, reports to configure). Read `references/audit-checklist.md`, then `events.md` and `insights.md`.
2. **Implement**: wire the tracker and the events in code, per framework. Read `references/tracker.md`, `events.md`, `frameworks.md`.

Usually audit first, then implement the plan.

## Workflow

1. **Check the instance version.** Features are version-gated (table below). Ask for the version or read it from the admin UI footer. If unknown, avoid 3.4+ features or flag them.
2. **Check what exists**: is a tracker already installed, with which `data-*` attributes, loaded where (root layout vs per page), duplicated by GTM or a plugin?
3. **Inventory** pages, user goals and conversion actions (`audit-checklist.md`).
4. **Map each action to a tracked item**: a pageview (URL), a named event with props, or a feature (performance, errors, revenue, links, pixels).
5. **Choose the reports** to configure (funnels, goals, journeys, attribution, revenue) and check each has the data it requires (`insights.md`, section "Report -> data required").
6. **Check tracker config and privacy** (`tracker.md`, `audit-checklist.md`).
7. **Output the plan** (audit) or **implement** it, then verify in the browser network tab (`POST` to `/api/send`, or your proxy path) and in Realtime.

## Version notes

| Version | Adds |
|---|---|
| 2.11 | `data-tag`, `data-exclude-search` |
| 2.14 | Revenue |
| 2.18 | Distinct ID, `data-before-send`, Attribution report |
| 3.0 | Segments, cohorts, Links, Pixels. MySQL dropped (PostgreSQL only) |
| 3.1 | Web Vitals (`data-performance`), session replay, boards, funnel per-step property filters |
| 3.2 | `data-auto-pageview`, heatmaps, property charts for number/boolean/date/array |
| 3.4 | `data-distinct-id`, annotations, MCP server, API keys, saved funnels and goals |
| 3.5 | Error tracking (`data-errors`), `window.umamiConfig`, `data-salt`, `data-salt-rotation` |
| 3.5.1 | Funnel strict order, back/forward pageviews, custom events count toward visit duration |

## Golden rules

- One script, loaded once in the root layout. Never per route, never also via GTM.
- Pageviews are automatic. Do not add manual `umami.track()` pageviews unless `data-auto-pageview="false"`.
- Never use `data-auto-track="false"` to go manual: it also kills performance, click events and history hooks. Use `data-auto-pageview="false"`.
- Event names: kebab-case `object-action`, max 50 chars, must not start with `= + - @`, tab or CR. One event plus a prop beats N events (`download-click` with `file`, not `download-pdf-a`).
- Props: low-cardinality strings, numbers as real numbers (JS only, `data-umami-event-*` are always strings), booleans as booleans.
- Never PII, emails, tokens or free text in props, distinct IDs or URLs. Hash identifiers (SHA-256, max 50 chars).
- `data-exclude-search="true"` strips UTMs and click IDs: do not set it if you use campaigns.
- `data-domains` is an exact hostname match: list apex and `www` separately.
- Funnel and goal steps must be a distinct URL or a named event. If a conversion has no unique URL, it needs an event.
- Test on the real instance: items in the "could not confirm" lists are unverified.

## References

| File | Read when |
|---|---|
| `references/tracker.md` | Installing or configuring the script, `umamiConfig`, `before-send`, privacy attributes |
| `references/events.md` | Writing events, props, identify, limits, naming, outbound/download/form patterns |
| `references/features.md` | Web Vitals, errors, replay, heatmaps, revenue, tags/A-B, links, pixels, server-side send, proxying, opt-out |
| `references/insights.md` | Choosing reports, knowing what data each needs, filters, segments, channels, UTM tagging |
| `references/frameworks.md` | Static HTML, Astro, Nuxt/Vue, Next.js, Vite SPA, GTM, hash routing |
| `references/audit-checklist.md` | Running an audit and writing the tracking plan |

Docs index: https://docs.umami.is/llms.txt (every page has a `.md` twin).
