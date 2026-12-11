#!/usr/bin/env bash
# Fallback when the veille-vault MCP is not loaded.
# Usage: discover-feed.sh <page-url>
# Prints one line per candidate: url<TAB>status<TAB>content-type
set -euo pipefail

page=${1:-}
[ -n "$page" ] || { echo "usage: $0 <page-url>" >&2; exit 2; }

UA='Mozilla/5.0 (veille-discover)'
origin=$(printf '%s' "$page" | sed -E 's#^(https?://[^/]+).*#\1#')
base=${page%%[?#]*}
base=${base%/}

html=$(curl -sL -m 15 -A "$UA" "$page" || true)

# <link rel="alternate" type="application/(rss|atom)+xml" href="...">
declared=$(printf '%s' "$html" | tr '\n' ' ' | grep -oiE '<link[^>]+>' \
  | grep -iE 'rel=["'\'']alternate["'\'']' \
  | grep -iE 'type=["'\'']application/(rss|atom)\+xml' \
  | sed -nE 's/.*href=["'\'']([^"'\'']+)["'\''].*/\1/Ip' || true)

resolve() {
  case "$1" in
    http://*|https://*) printf '%s\n' "$1" ;;
    //*) printf 'https:%s\n' "$1" ;;
    /*) printf '%s%s\n' "$origin" "$1" ;;
    *) printf '%s/%s\n' "$base" "$1" ;;
  esac
}

{
  printf '%s\n' "$declared" | while IFS= read -r h; do [ -n "$h" ] && resolve "$h"; done
  for g in feed feed/ feed.xml rss rss.xml atom.xml index.xml feeds/posts/default; do
    printf '%s/%s\n' "$origin" "$g"
    [ "$base" != "$origin" ] && printf '%s/%s\n' "$base" "$g"
  done
} | awk '!seen[$0]++' | while IFS= read -r u; do
  out=$(curl -sIL -m 10 -A "$UA" -o /dev/null -w '%{http_code}\t%{content_type}' "$u" 2>/dev/null || printf '000\t')
  code=${out%%$'\t'*}
  # keep declared links always, guesses only when they answer 200
  if [ "$code" = 200 ] || printf '%s\n' "$declared" | grep -qF -- "${u#"$origin"}"; then
    printf '%s\t%s\n' "$u" "$out"
  fi
done
