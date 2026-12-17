# Features

## Web Vitals (3.1+)

Docs: https://docs.umami.is/docs/performance

- Enable with `data-performance="true"`. Metrics: LCP, INP, CLS, FCP, TTFB (plus `duration`).
- Dashboard Performance tab: p50/p75/p95, breakdown by page (path or title) and environment (device or browser).
- Thresholds good/poor: LCP 2500/4000 ms, INP 200/500 ms, CLS 0.1/0.25, FCP 1800/3000 ms, TTFB 800/1800 ms.
- Server accepts `lcp`, `inp`, `fcp`, `ttfb` in 0 to 60000, `cls` in 0 to 100.
- Flushed every 10 s, on hidden, `pagehide`, prerender change and before each SPA navigation. Background-tab and prerender fixes landed in 3.5.
- Manual pageviews: `data-auto-pageview="false"`, never `data-auto-track="false"`.

## Error tracking (3.5+)

Docs: https://docs.umami.is/docs/error-tracking

- `data-errors="true"`, optional `data-release` (e.g. `web@1.4.2`) and `data-environment`.
- Handled errors: `umami.captureException(error, { release, environment, tags, fingerprint })`. Requires `data-errors`.
- `tags`: up to 20 string pairs, credential-looking keys (`password`, `token`, `cookie`, `email`) dropped. `fingerprint`: up to 5 strings replacing automatic grouping.
- Limits: 20 errors per page per minute, duplicates within 1 s ignored, message 2000 chars, stack 16000, payload 48000 bytes (413 above), 120 per website per minute (`ERRORS_PER_MINUTE`, 429).
- URLs stored without query or hash. Emails, JWTs, secret-like values redacted, best effort only: do not rely on it.
- Not captured: errors before the tracker loads, resource load failures, worker errors, cross-origin "Script error" without CORS.
- `beforeSend` gets type `error`, return `false` to drop. Errors create no pageviews or events.
- UI statuses: Unresolved, Resolved, Ignored. Filters: status, release, environment, browser, path, text.

## Session replay (3.1+) and heatmaps (3.2+)

Docs: https://docs.umami.is/docs/replays, https://docs.umami.is/docs/heatmaps

- Separate script: `<script defer src="https://stats.example.com/recorder.js" data-website-id="UUID"></script>`. Reads `umamiConfig` (`websiteId`, `hostUrl`) too.
- Enable per website: Websites, Edit, Replays & Heatmaps. Settings are server-side: sample rate (default 0.15), heatmap sample rate (default 0.15), mask level `moderate` or `strict` (strict masks all text), max duration 300000 ms, `blockSelector`.
- Heatmaps record click and scroll. Filters: page, click or scroll, screen width.
- Heatmap preview iframes the site: the site needs a CSP `frame-ancestors` entry for the Umami origin and no `X-Frame-Options` DENY or SAMEORIGIN.
- Mask or block sensitive forms (`blockSelector`, `strict`) before enabling on pages with personal data.
- Cloud keeps replays 30 days, self-hosted never auto-deletes.

## Revenue (2.14+)

Docs: https://docs.umami.is/docs/revenue

```js
umami.track('purchase', { revenue: 19.99, currency: 'USD' });
```

- Attributes work but values are strings: prefer JS.
- A revenue row is saved only if `revenue` is a finite number or numeric string greater than 0 and `currency` is a non-empty string.
- `currency` is ISO 4217 (54 codes supported). Unknown codes fall back to USD in the insight. Currency is chosen when creating the Revenue insight.
- `revenue < 1e14`. Works server-side with the same props in `data`.

## Tags and A/B (2.11+)

Docs: https://docs.umami.is/docs/tags

- `data-tag="homepage-layout-b"` on the script, max 50 chars. Static per page load: serve a different value per variant server-side.
- Per call: `umami.track(p => ({ ...p, tag: 'x' }))`.
- Filter by tag on Overview. "More" on a metric card breaks views down by tag.

## Links and pixels (3.0+, no tracker needed)

Docs: https://docs.umami.is/docs/links, https://docs.umami.is/docs/pixels

- Links: short redirects `https://stats.example.com/q/<slug>`, created in the UI or `POST /api/links`. Fields: name, destination, optional preview (Open Graph), `utm_*`. UTMs override existing destination query keys. Records clicks, unique visitors, referrers, geography. Clicks on the raw destination are not recorded. Good for social bios, QR codes, newsletters.
- Pixels: tracking image for HTML emails and JS-free pages, created in the UI or `POST /api/pixels` (`name`, `slug`). Umami shows the embed code after saving. Unverified: the public embed URL format is not in official docs, copy it from the UI.
- `/api/send` accepts `link` or `pixel` UUID instead of `website` (exactly one of the three).

## Server-side sending

Docs: https://docs.umami.is/docs/api/sending-stats, https://docs.umami.is/docs/guides/send-server-side-events

```bash
curl -X POST https://stats.example.com/api/send \
 -H 'Content-Type: application/json' -H 'User-Agent: MyService/1.0' \
 -d '{"type":"event","payload":{"website":"UUID","hostname":"example.com","language":"en-US","url":"/checkout","name":"payment-received","data":{"revenue":49.99,"currency":"USD"}}}'
```

- Types: `event` (a pageview if `name` absent), `identify`, `performance`, `error`. No auth token.
- A valid non-bot `User-Agent` is required, otherwise the server returns `{beep:'boop'}` and stores nothing (unless `DISABLE_BOT_CHECK`).
- Payload fields: `website`, `hostname`, `language`, `screen`, `url`, `referrer`, `title`, `name`, `tag`, `id`, `data`, `salt`, `timestamp` (Unix seconds, allows backfill), `ip`, `userAgent`, `browser`, `os`, `device`.
- Response `{cache, sessionId, visitId}`: send `cache` back as the `x-umami-cache` header for session continuity.
- Errors: 400 invalid, 403 blocked (`IGNORE_IP`/ASN), 413 error payload too big, 429 error quota, 500 retry.
- Batch: `POST /api/batch` with a JSON array, response `size`, `processed`, `errors`, `details[index]`, `cache`.
- Clients: `@umami/node` (`umami.init({ websiteId, hostUrl })`, `umami.track(...)`). Python and Go listed at https://docs.umami.is/docs/integrations.
- Use for events the browser cannot see: payments confirmed by webhook, signups, cron jobs.

## Ad blockers and proxying

Docs: https://docs.umami.is/docs/bypass-ad-blockers

- Reverse proxy `/stats.js` to the script and `/api/send` to the collector, set `data-host-url` to your own domain.
- Or self-host a copy of the script (can go stale).
- Self-hosted env vars: `TRACKER_SCRIPT_NAME` (rename `script.js`, path allowed), `COLLECT_API_ENDPOINT` (rename `/api/send`, tracker picks it up).
- Other env vars (https://docs.umami.is/docs/environment-variables): `IGNORE_IP` (IPs and CIDRs), `IGNORE_ASN` (3.5.1 per release notes, 3.6.0 per env docs: unverified), `CLIENT_IP_HEADER`, `TRUSTED_PROXIES` (needed behind a proxy or all visitors share one IP), `DISABLE_BOT_CHECK`, `CORS_MAX_AGE`, `BASE_PATH`, `ENABLE_CLIENT_SALT`, `SALT_ROTATION` (default monthly), `ERRORS_PER_MINUTE`, `MCP_ENABLED`.

## Opt-out and own visits

Docs: https://docs.umami.is/docs/exclude-my-own-visits

- Per browser and origin: `localStorage.setItem('umami.disabled', 1)`, undo with `removeItem`.
- Server-wide: `IGNORE_IP`.
- Dev and staging: use `data-domains` with the production hostnames only.
