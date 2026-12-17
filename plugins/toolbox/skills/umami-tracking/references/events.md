# Events, props, identify

Docs: https://docs.umami.is/docs/track-events, https://docs.umami.is/docs/tracker-functions, https://docs.umami.is/docs/event-data, https://docs.umami.is/docs/distinct-ids

## Naming conventions

- kebab-case `object-action`: `download-click`, `install-copy`, `signup-submit`, `outbound-click`, `theme-switch`.
- One event plus a prop, not N events: `download-click` with `file`, never `download-report-pdf`. Event names are the cardinality that hurts most (funnel and goal pickers list them all).
- String props must be low cardinality (plan, location, language, file name from a known set). No free text, no IDs per user, no timestamps.
- Numbers as numbers, booleans as booleans, via `umami.track` (JS). Needed for numeric stats and property filters.
- Never PII, emails, tokens, full names or search queries in props or distinct ids. Hash identifiers.
- Stay under the limits below.

## HTML attributes

```html
<button data-umami-event="signup-click" data-umami-event-plan="pro" data-umami-event-location="hero">Sign up</button>
```

- Click only. Form `submit` and `change` are not covered.
- Values are always strings (`"29.99"` is a string). The prop key is the suffix verbatim, not camelCased: `data-umami-event-order-id` gives `order-id`.
- One capture-phase click listener on `document`, using `closest('[data-umami-event]')`: any element works, and since 3.2 a container with children too.
- Empty `data-umami-event` sends nothing.
- For `<a href>` without `target=_blank` and no modifier key, navigation waits for the `beforeSend` promise.
- Docs claim other listeners on the element do not fire. Unverified, no `stopPropagation` found in source: test it if the element has its own handler.
- `data-umami-event-url` has no special meaning, it is an ordinary prop.

## `umami.track`

```js
umami.track();                              // pageview with defaults
umami.track('name');                        // defaults + name
umami.track('name', { plan: 'pro', n: 1 }); // defaults + name + data
umami.track({ website: 'UUID', url: '/home', title: 'Home' }); // object: sent AS-IS, no defaults merged
umami.track(p => ({ ...p, url: '/home', title: 'Home' }));      // function gets defaults
umami.track(p => ({ ...p, name: 'x', data: { a: 1 }, timestamp: Math.floor(Date.now() / 1000) })); // Unix seconds
```

- Event data needs an event name.
- Prefer the function form to keep defaults (hostname, language, screen, referrer, tag, id).
- Guard calls: `window.umami?.track(...)` (the script may be blocked or not loaded yet).
- Other server-accepted payload fields: `link`, `pixel` (UUIDs), `ip`, `userAgent`, `browser`, `os`, `device`, `timestamp`.

## Identify (2.13+, Distinct ID 2.18+)

```js
umami.identify('uid');
umami.identify('uid', { plan: 'pro' });
umami.identify({ id: 'uid', plan: 'pro' });  // id taken from the object
umami.identify({ plan: 'pro' });             // session data only, keeps existing id
```

- Page-load alternative: `data-distinct-id="uid"` (3.4+), better for server-rendered logged-in pages because the first pageview is already identified.
- Events sent before `identify` stay anonymous and may land in another session.
- Session data only comes from `identify`, `data-distinct-id` or `id` plus `data` in the send API. It feeds Sessions, session properties, "Session data" filters.
- The ID links sessions across devices, it does not merge them.
- Use an internal ID or SHA-256 hash, never an email (docs examples use emails, do not copy them). Max 50 chars on the server.
- Docs: https://docs.umami.is/docs/sessions, https://docs.umami.is/docs/guides/identify-logged-in-users

## Limits and types

| Item | Limit or rule |
|---|---|
| Event name | 50 chars. Truncation vs rejection unverified. |
| `name` or `tag` first char | Must not be `=`, `+`, `-`, `@`, tab, CR (CSV-injection guard). Validation fails, the event is rejected. |
| Tag | 50 |
| URL, page title | 500 |
| Hostname | 100 |
| Language | 35 |
| Screen | 11 |
| Distinct id | 50 |
| String value | 500, truncated |
| Data key | 500 (constants.ts). Docs silent. |
| Properties per object | 50 per docs. Not seen enforced in source: do not rely on either way. |
| Nesting depth | 32 (validation) |
| Numbers | 4 decimals (`toFixed(4)`). Standalone `abs < 1e15` or validation fails. |
| Arrays | Stored as one JSON string, type array. If the JSON is longer than 500 chars the value becomes `null` (not truncated). Counts as one property. |
| Booleans | Stored `'true'`/`'false'`, type boolean |
| Dates | A string matching `DATETIME_REGEX` that `Date.parse` accepts is stored as ISO UTC date. A JS `Date` works via JSON serialization. Exact accepted formats unverified. |
| Nested objects | Flattened to dot paths (`a.b.c`). Arrays are not flattened. |
| Other types | `undefined`, functions, bigint, symbol fall to string |
| Revenue | `revenue >= 1e14` fails validation when `currency` is set |
| Currency | 10 chars |

Type ids: string 1, number 2, boolean 3, date 4, array 5. Source: https://github.com/umami-software/umami/blob/master/src/lib/data.ts

## Patterns

Outbound links (https://docs.umami.is/docs/guides/track-outbound-links). The tracker has no native outbound or download detection.

```html
<a href="https://ext.example.org" data-umami-event="outbound-click" data-umami-event-url="https://ext.example.org">Repo</a>
```

File downloads (https://docs.umami.is/docs/guides/track-file-downloads): one event, a `file` prop.

```html
<a href="/files/report.pdf" data-umami-event="download-click" data-umami-event-file="report.pdf">Report</a>
```

Forms (https://docs.umami.is/docs/guides/track-form-submissions): put attributes on the submit button (click based). For AJAX forms call `umami.track('form-submit', { form: 'contact' })` in the success handler, so failed submits are not counted.

Copy-to-clipboard (install commands): fire on the copy button click, or the `copy` event:

```js
document.addEventListener('click', (e) => {
  const b = e.target.closest('[data-copy]');
  if (b) window.umami?.track('install-copy', { command: b.dataset.copy });
});
```

Delegated handler for dynamic DOM (SPA, injected content, lists rendered later). A script that rewrites attributes at load misses later links, so listen once on `document`:

```js
document.addEventListener('click', (e) => {
  const a = e.target.closest('a[href]');
  if (!a || !window.umami) return;
  const u = new URL(a.href, location.href);
  if (/\.(pdf|zip|tar|gz|dmg|exe|iso|csv|xlsx?|docx?|pptx?|mp[34])$/i.test(u.pathname)) {
    window.umami.track('download-click', { file: u.pathname.split('/').pop() });
  } else if (/^https?:$/.test(u.protocol) && u.host !== location.host) {
    window.umami.track('outbound-click', { host: u.host });   // host, not full URL: lower cardinality
  }
});
```

Do not combine this with `data-umami-event` on the same element (double count). With `target=_blank` or modifier keys the page stays, so `track` is safe. For same-tab navigation `keepalive` covers the send.
