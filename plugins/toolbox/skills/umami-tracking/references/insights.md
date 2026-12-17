# Reports: what each one needs

Docs index: https://docs.umami.is/llms.txt. Date range and filters set on the overview apply to every report (https://docs.umami.is/docs/insights). Reports are built from pageviews (event_type 1) and custom events (2). Custom events exist only if instrumented. Other event types: 3 link, 4 pixel, 5 performance.

## Reports: question, parameters, data needed

| Report (since) | Question | Parameters | Needs |
|---|---|---|---|
| Overview, Realtime | Traffic now and over time. Realtime: last 30 min, 10 s refresh | Date range, filters | Tracker script |
| Compare (2.12) | Change vs previous period or year | `compare=prev\|yoy`. 3.5+: ongoing period compares only the elapsed part | Pageviews |
| Breakdown (2.5) | Views, visitors, visits, bounce rate, duration split by fields | `fields` (default Path), filters. Allowed values undocumented | Pageviews |
| Funnel (2.3) | Where visitors drop off across ordered steps | Window (minutes, max gap between steps). 2+ steps: Viewed page (exact URL or trailing `*`, e.g. `/docs*`) or Triggered event (name). 3.5.1 strict order. 3.1 per-step property filters | Each step a distinct URL or named event. Page steps match only pageviews, event steps only custom events |
| Goal (2.12) | Share of visitors who did one action | One Viewed page or Triggered event. Conversion = users who did it / all users in range | One URL or one event name. No event-property goal: use filters. URL match exact vs wildcard: unverified |
| Journey (2.12) | Most common paths | Steps (3 to 7 in UI), optional start and end step (page or event) | Pageviews. Event nodes only if tracked |
| Retention (2.5) | Visitors returning on day N after first visit | Month and year. Rows are cohorts | Pageviews. Monthly salt rotation (default) breaks cross-period retention for anonymous visitors: use `data-distinct-id` or `identify` |
| UTM (2.11) | Views per `utm_source/medium/campaign/term/content` | Date range | Landing URLs with `utm_*`. `data-exclude-search` must not be true |
| Revenue (2.14) | Revenue by country, region, referrer, channel | Currency (required). Metric bar, chart (cumulative mode), table | Event with `revenue` (>0) and `currency` |
| Attribution (2.18) | Which referrers, paid ads, UTMs led to a conversion | Model `first-click`/`last-click`, type (page or event), conversion value (all required) | A conversion step plus referrers, UTMs or click IDs on landing |
| Performance (3.1) | LCP, INP, CLS, FCP, TTFB at p50/p75/p95 | By page or environment | `data-performance="true"` |
| Events | Event counts, properties and values | Properties tab | `umami.track(name, props)` |
| Sessions | Activity, visitor profile, session properties | Search by distinct id, city, browser, OS, device | `identify` or `data-distinct-id` for properties |
| Replays, Heatmaps | Recordings, click and scroll maps | Sample rates, mask level | `recorder.js` plus website toggle |
| Errors (3.5) | Grouped errors, status triage | status, release, environment, browser, path, text | `data-errors="true"` |
| Annotations (3.4) | Notes (500 chars) on the traffic chart | n/a | Edit access. Mark releases and campaigns |

Funnel example: `/pricing` page, then event `signup-click`, then event `signup-complete`, window 60. Fire `umami.track('signup-complete')` on success unless a unique thank-you URL exists.

Attribution types: `path` matches `url_path`, anything else matches `event_name`. First-click uses the earliest event in the session, last-click the latest before conversion. Output top 20 per dimension (distinct sessions): `referrer` (own hostname excluded), `paidAds`, the five UTMs. `paidAds` from click IDs, first match wins: `gclid`, `fbclid`, `msclkid`, `ttclid`, `li_fat_id`, `twclid`.

## Report -> data required

| Report | Required tracked data |
|---|---|
| Overview, Compare, Breakdown, Realtime | Tracker script, pageviews |
| Retention | Pageviews. Stable ID (`data-distinct-id` or `identify`) for cross-salt-period retention |
| Journey | Pageviews. Event names for event nodes |
| UTM | Landing URLs with `utm_*`, no `data-exclude-search` |
| Channels | Referrer and/or `utm_medium` and `utm_source`, click IDs in URL |
| Funnel | 2+ steps (URL or named event) plus a window |
| Goal | One URL or one event name |
| Attribution | Conversion page or event plus referrers, UTMs or click IDs |
| Revenue | Event with `revenue` > 0 and ISO `currency` |
| Events + Properties | `umami.track(name, {k: v})`. Typed values only via JS |
| Event property numeric stats | Number-typed prop on a named event |
| Sessions, session properties | `identify` or `data-distinct-id` with data |
| Performance | `data-performance="true"` |
| Errors | `data-errors="true"`, optional release/environment, `captureException` for handled |
| Replays, Heatmaps | `recorder.js`, website toggle, sample rates |
| Tags and A/B | `data-tag="variant"` |
| Links, Pixels | Created in the UI, no tracker |

## Filters, segments, cohorts

Docs: https://docs.umami.is/docs/filters, https://docs.umami.is/docs/segments, https://docs.umami.is/docs/cohorts

- Fields: Path, Query, Page Title, Referrer, Country, Region, City, Browser, OS, Device, UTM (source, medium, campaign, content, term), Hostname, Distinct ID, Tag, Event. `language` and `screen` exist as API filters.
- Match mode All (AND) or Any (OR, 3.1). Operators: `eq neq s ns c dnc re nre t f gt lt gte lte bf af` (regex since 3.1). Operators depend on property type (string, number, boolean, date, array).
- Property filters: session data filters work on every report page, event property filters on the Events page only.
- Filters live in the URL query string. `excludeBounce` toggle (3.1).
- Segments (3.0): saved filter sets, reports and API take `segment=<id>`. Session-property filters in segments since 3.4. The API filter object schema is undocumented.
- Cohorts (3.0): users who visited a URL or triggered an event in a date range, `cohort=<id>`. A custom range makes it static.

## Event data numeric stats

Events page, Properties tab lists each property with values and counts. API `/event-data/...` (needs `eventName`, `propertyName`):

- Numeric: `numeric-stats` returns `{total (sum), average, median, min, max}`, `numeric-series`.
- String: `values` returns `{value, total, grandTotal}`, `property-series`.
- Array: `array-series` counts each element. Date: `date-series`.
- Listing: `properties`, `fields`, `events`, `stats`, `pivot`. `/session-data/...` mirrors these for session properties.
- 3.5.1: board component for event properties, "Other" slice beyond top 100 values.
- Unverified: how the UI aggregates numeric props (sum or average), allowed `metric` values for `numeric-series`.

## Channel classification

Source: `getChannelMetrics.ts` and `constants.ts`. Resolved per visit (first non-empty event channel, else `direct`), counted as distinct sessions. First match wins, case-insensitive substring matching:

1. No referrer and no query: `direct`.
2. Query contains a paid param: `paidAds`. Params: `gclid=`, `msclkid=`, `ttclid=`, `li_fat_id=`, `twclid=`, `dclid=`, `epik=`, `rdt_cid=`, `scid=`, `ob_click_id=`, `pc_id=`, `ad_id=`, `aid=`, `utm_medium=cpc|paid|paid_social`, `utm_source=google`. (`fbclid` is parsed for Attribution but is not in this channel list.)
3. `utm_medium` contains `referral`, `app` or `link`: `referral`. Contains `affiliate`: `affiliate`. `utm_medium` or `utm_source` contains `sms`: `sms`.
4. Referrer in LLM domains (chatgpt.com, claude.ai, copilot.microsoft.com, gemini.google.com, meta.ai, perplexity.ai): `llm`.
5. Search domains (google., bing.com, duckduckgo.com, ecosia.org, baidu.com, yandex, search.brave.com, msn.com) or medium contains `organic`: `organicSearch`, or `paidSearch` if medium contains `ppc`, `retargeting`, `paid` (Postgres also treats a medium starting with `p` as paid, ClickHouse uses `cp`).
6. Social domains (facebook.com, instagram.com, linkedin., reddit., x.com, twitter.com, t.co, tiktok., news.ycombinator.com, bsky.app, threads.net, pinterest., snapchat., and a few more): `organicSocial` or `paidSocial`.
7. Email domains (gmail., outlook., hotmail., mail.yahoo., proton.me, protonmail.) or medium contains `mail`: `email`.
8. Shopping domains or medium contains `shop`: `organicShopping`/`paidShopping`. Video domains (youtube., twitch.) or medium contains `video`: `organicVideo`/`paidVideo`.
9. Any other referrer differing from the hostname: `referral`. Otherwise unclassified.

Postgres strips `www.` from the hostname before the referral check, ClickHouse does not.

Tag links so they classify right:

| Source | Tag |
|---|---|
| Newsletter, transactional mail | `utm_medium=email` (referrer detection only covers webmail) |
| Paid ads | `utm_medium=cpc` or `paid`, or keep the click ID |
| Paid social | `utm_medium=paid_social` |
| SMS | `utm_medium=sms` |
| Partner, affiliate | `utm_medium=affiliate` |
| Links from other sites you control | `utm_medium=referral` |

UTMs and click IDs are parsed server-side from the page URL query on pageviews and custom events (not identify or performance). Parsed: `utm_source`, `utm_medium`, `utm_campaign`, `utm_content`, `utm_term`, `gclid`, `fbclid`, `msclkid`, `ttclid`, `li_fat_id`, `twclid`. Referrer domain is lowercased, `www.` removed, cleared when equal to the event domain.

## Boards, shares, API, MCP

- Boards (3.1, https://docs.umami.is/docs/using-boards): types mixed, website, pixel, link. Up to 4 columns per row. Components include metrics bar, visitors chart, metrics table, map, text, and for websites: Goal, Funnel (saved ones), events chart, UTM, revenue, realtime.
- Share URL (https://docs.umami.is/docs/enable-share-url): Website, Edit, Share URL. Choose which views are public (Overview, Events, Sessions, Realtime, Compare, Breakdown, Goals, Funnels, Journeys, Retention, UTM, Revenue, Attribution). Check no PII sits in props before sharing.
- Teams roles: owner, manager, member, view-only.
- Metrics API `GET /api/websites/{id}/metrics?type=`: `path, entry, exit, title, query, hostname, referrer, domain, channel, event, tag, browser, os, device, screen, language, country, region, city, distinctId, utmSource, utmMedium, utmCampaign, utmContent, utmTerm`. Other values return 400. Rows `{x, y}`. Auth: Bearer token or `umami_` API key.
- MCP (3.4, https://docs.umami.is/docs/mcp): read-only, `MCP_ENABLED=1`, endpoint `/mcp`, `umami_` API key. Tools include `get_website_stats`, `get_events`, `get_event_properties`, `list_funnels`, `run_funnel`, `get_goals`, `run_journey`, `run_retention`, `run_attribution`, `get_revenue`, `get_performance`. Useful to verify a plan after deployment.
- Export: `GET /websites/{id}/export` (base64 ZIP of CSVs). No self-serve import.

## Privacy model

Docs: https://docs.umami.is/docs/metric-definitions, https://docs.umami.is/docs/faq

- No cookies. Session = hash of website ID, IP, user agent and salt (default monthly rotation, visit ID hourly). A visitor is a unique session per salt period, so the same person is new after rotation.
- IP used only for hashing and geo. Stored per event: path and query, referrer, title, hostname, browser, OS, device, screen, language, geo, event name and data, tag, UTM, click IDs, distinct id.
- Self-hosted keeps data until deleted. No retention TTL setting found.
