# Frameworks

Docs: https://docs.umami.is/docs/guides/track-single-page-apps, https://docs.umami.is/docs/integrations

## Install per stack

| Stack | Install |
|---|---|
| Static HTML | `<script defer src=... data-website-id=...>` in `<head>`. Nothing else. |
| Vue, React (Vite), Angular | Same tag in `index.html` (`src/index.html` for Angular) |
| Next.js | `next/script` in the root layout: `<Script strategy="afterInteractive" src="https://stats.example.com/script.js" data-website-id="UUID" />` |
| Nuxt | `app.head.script` in `nuxt.config.ts` with `src`, `defer: true`, `data-website-id`. Community module `nuxt-umami` exists. |
| Astro | See below |
| GTM | See below |
| Gatsby, Docusaurus, Eleventy, VuePress, WordPress | Plugins listed on the integrations page |

Load the script once in the root layout, not per route.

## SPA behaviour

- The tracker wraps `history.pushState` and `replaceState` (original runs first) and listens to `popstate`. With auto-pageview on, `track()` fires 300 ms after a change. A URL equal to the current one is skipped. No debounce.
- 3.5.1: back/forward navigations are tracked, hash-only `popstate` changes are ignored.
- Do not call bare `umami.track()` in `useEffect`, `onMounted` or router hooks while auto-pageview is on: duplicated pageviews.
- Manual mode: `data-auto-pageview="false"` plus `umami.track()` on each route change. Never `data-auto-track="false"` (kills performance, clicks, history hooks).
- Custom events count toward visit duration (3.5.1): a one-page visit with an event is no longer a bounce.

## Hash routing

Docs say `/#/page` routes are tracked by default and `data-exclude-hash="true"` turns that off. Current source ignores hash-only `popstate` changes (a hash-only `pushState` still counts). So pure hash routing via `<a href="#/x">` may not be tracked in 3.5.1. Unverified: test it. Fallback:

```js
addEventListener('hashchange', () => umami.track(p => ({ ...p, url: '/' + location.hash })));
```

Use it only with `data-auto-pageview="false"`, or accept duplicates after checking.

## Astro (not in official docs, inference: test it)

- Add `is:inline` to the tracker tag. Astro otherwise hoists or bundles plain `<script>` tags, which breaks `data-*` single-load behaviour.

```astro
<script is:inline defer src="https://stats.example.com/script.js" data-website-id="UUID"></script>
```

- View Transitions (`<ClientRouter />`) use the History API, so the `pushState` hook should catch navigations. Do not add an `astro:page-load` pageview: double counting risk.
- The third-party `@yeskunall/astro-umami` reportedly adds `data-astro-rerun`: unverified. A rerun could duplicate history wrapping, though 3.1 added a double-init guard.
- Put the tag in the shared layout so it is in `<head>` on every page.
- Event listeners added in page scripts need re-binding after View Transitions swaps, or use the delegated handler from `events.md` on `document`.

## GTM

Docs: https://docs.umami.is/docs/google-tag-manager. GTM strips `data-*` on script tags. Create the element in a Custom HTML tag with `setAttribute('data-website-id', ...)`, or set `window.umamiConfig` (3.5+) first. Never run GTM and a hardcoded tag together.

## Checklist after wiring

- Network tab: exactly one `POST` per navigation, to `/api/send` (or the proxy path), status 200.
- Realtime shows the visit. Check the hostname matches `data-domains`.
- Navigate client-side, back and forward: one pageview each.
- Trigger each planned event once, confirm it in Events, and its props in the Properties tab.
- No duplicate script in the DOM, no ad-blocker false negatives (test with blockers on if the audience is technical).
