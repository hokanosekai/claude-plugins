# Tracker configuration

Docs: https://docs.umami.is/docs/tracker-configuration
Source (authority on conflict): `src/tracker/index.ts` in umami-software/umami (TypeScript since 3.3).

Each setting is read from the script `data-*` attribute first, then from `window.umamiConfig.<camelCase>`. A script attribute wins.

## Attributes

| Attribute | Since | Default | Effect and gotchas |
|---|---|---|---|
| `data-website-id` | n/a | none | Required. Without it nothing is sent. |
| `data-host-url` | 2.0 | script's own directory | Origin receiving data. Required for proxies, self-hosted script copies, injected scripts. Trailing slash stripped. |
| `data-auto-track` | 2.0 | on | `"false"` skips tracker init entirely: no pageviews, click events, history hooks, performance. Only `umami.*` functions remain. |
| `data-auto-pageview` | 3.2 | on | `"false"` disables only automatic pageviews (SPA ones too). Click events, performance, errors stay on. Use this for manual pageviews. |
| `data-domains` | 2.0 | empty | Comma list matched exactly against `location.hostname`. List apex and `www` separately. Not listed means tracking disabled. |
| `data-tag` | 2.11 | none | Sent as `tag` (max 50). See `features.md`. |
| `data-distinct-id` | 3.4 | none | Read once at load, identifies the first pageview. Max 50 chars. |
| `data-salt` | 3.5 | none | Mixed into the session salt. Needs server `ENABLE_CLIENT_SALT`, else ignored. Max 100. |
| `data-salt-rotation` | 3.5 | none | `hourly`, `daily`, `weekly`, `monthly` (UTC, weeks start Sunday). Ignored if `data-salt` is set. Needs `ENABLE_CLIENT_SALT`. |
| `data-performance` | 3.1 | off | `"true"` enables Core Web Vitals. |
| `data-errors` | 3.5 | off | `"true"` captures uncaught errors and unhandled rejections. Required for `umami.captureException()`. |
| `data-release` | 3.5 | `""` | Release label on errors, max 100. Needs `data-errors`. |
| `data-environment` | 3.5 | `production` | Environment label on errors, max 50. Needs `data-errors`. |
| `data-exclude-search` | 2.11 | off | Strips the query string from URL and referrer. Kills UTMs and click IDs. |
| `data-exclude-hash` | 2.16 | off | Strips the hash. |
| `data-do-not-track` | 2.17 | off | Disables tracking when DNT is `1`, `'1'` or `'yes'`. Not a consent solution (docs). |
| `data-before-send` | 2.18 | none | Name of a global function. It must exist before the tracker loads. |
| `data-fetch-credentials` | 3.0.1 | `omit` | Credentials mode of the POST. `include` only if a proxy needs cookies. |

Any value other than the literal `"false"` keeps `auto-track` and `auto-pageview` on. `performance`, `errors`, `exclude-*`, `do-not-track` are on only for the literal `"true"`.

## `data-before-send`

```html
<script defer src="https://stats.example.com/script.js"
  data-website-id="UUID" data-host-url="https://stats.example.com"
  data-domains="example.com,www.example.com" data-exclude-search="true"
  data-performance="true" data-errors="true" data-release="web@1.4.2"
  data-before-send="beforeSend"></script>
<script>function beforeSend(type, p){ return p.url.startsWith('/admin') ? false : p }</script>
```

- Signature `function h(type, payload) { return payload }`. A falsy return cancels the send.
- `type` is `event`, `identify`, `performance` or `error`.
- A returned thenable only delays link navigation (3.5.1).
- Use it to drop admin pages, scrub PII from `url` or `data`, or drop noisy errors.
- The function must be defined in a script that runs before the tracker (the tracker is `defer`, so an inline script above it works).

## `window.umamiConfig` (3.5+)

```html
<script>
window.umamiConfig = { websiteId: 'UUID', hostUrl: 'https://stats.example.com',
  domains: ['example.com', 'www.example.com'], excludeSearch: true };
</script>
```

- Set before any Umami script loads. Keys camelCase: `websiteId`, `hostUrl`, `domains` (array or string), `excludeSearch`, `beforeSend` (function or name), and the others by the same rule.
- If `websiteId` is set, the tracker starts even with no `document.currentScript` (injected scripts, bundles). Also set `hostUrl` then, it cannot be inferred.
- The replay recorder reads `websiteId` and `hostUrl` from it too.
- Useful with GTM, which strips `data-*` on script tags.

## Tracker behaviour

- The script is not injected twice (3.1 guard).
- Requests: `POST` with `keepalive`, body `{type, payload}`, headers `x-umami-website-id`, `x-umami-hostname`, `x-umami-cache` once a token exists.
- Cookieless: identity is in memory plus a server cache token.
- Tracking is disabled when: server returned `disabled`, no website id, `localStorage['umami.disabled']` truthy, `window.name === 'umami.disabled'` in a frame, `data-domains` set and hostname not listed, `data-do-not-track="true"` and DNT on. Errors respect all of these.
- Default payload: `hostname`, `language`, `referrer`, `screen`, `title`, `url`, `website`, plus `tag`, `id` (distinct id), `salt` when set.
- Self-hosted env vars that change tracker behaviour: `TRACKER_SCRIPT_NAME`, `COLLECT_API_ENDPOINT`, `ENABLE_CLIENT_SALT`, `SALT_ROTATION`, `IGNORE_IP`, `DISABLE_BOT_CHECK` (see `features.md`).
