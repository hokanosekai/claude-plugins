#!/usr/bin/env bash
# Heuristic coverage report: which bullets and table rows of hand-written rules
# show up (by key terms) in the rendered rules. Prints markdown on stdout.
# Usage: coverage.sh <rendered-dir> <old-rules-dir> [old-file.md ...]
# Without file names, every *.md of <old-rules-dir> is checked.
#
# A line (a "- " bullet or a table row, headings/prose/frontmatter/code blocks skipped) is
# "covered" when >= 60 % of its distinct tokens appear anywhere in the rendered rules.
# Tokens: lowercased, split on non-alphanumerics, kept when length >= 4 or purely numeric.
# A line with backticked spans is scored on those spans only (identifiers), plus bare numbers;
# a line without any is scored on all its words.
set -euo pipefail

NEW="${1:-}" OLD="${2:-}"
{ [ -d "$NEW" ] && [ -d "$OLD" ]; } || { echo "usage: coverage.sh <rendered-dir> <old-rules-dir> [old-file.md ...]" >&2; exit 2; }
shift 2
FILES=()
if [ $# -gt 0 ]; then for f in "$@"; do FILES+=("$OLD/$(basename "$f")"); done
else for f in "$OLD"/*.md; do FILES+=("$f"); done; fi

export LC_ALL=C.UTF-8
cat "$NEW"/*.md | awk '
{ s = tolower($0); gsub(/[^[:alnum:]]+/, " ", s); n = split(s, w, " ")
  for (i = 1; i <= n; i++) if (length(w[i]) >= 4 || w[i] ~ /^[0-9]+$/) print w[i] }' | sort -u > "${TMPDIR:-/tmp}/cov.$$"
trap 'rm -f "${TMPDIR:-/tmp}/cov.$$"' EXIT

awk -v known="${TMPDIR:-/tmp}/cov.$$" '
BEGIN { while ((getline w < known) > 0) have[w] = 1 }
function check(line, txt,   s, n, w, i, seen, tot, hit, rest, code) {
    code = ""; rest = txt
    while (match(rest, /`[^`]*`/)) { code = code " " substr(rest, RSTART + 1, RLENGTH - 2); rest = substr(rest, RSTART + RLENGTH) }
    s = (code != "") ? (code " " rest) : txt
    if (code != "") { t2 = rest; gsub(/[^0-9]+/, " ", t2); s = code " " t2 }
    s = tolower(s); gsub(/[^[:alnum:]]+/, " ", s); n = split(s, w, " ")
    tot = 0; hit = 0
    for (i = 1; i <= n; i++) {
        if (!(length(w[i]) >= 4 || w[i] ~ /^[0-9]+$/) || (w[i] in seen)) continue
        seen[w[i]] = 1; tot++
        if (w[i] in have) hit++
    }
    if (tot == 0) return
    total[FILENAME]++
    if (hit / tot >= 0.6) cov[FILENAME]++
    else { b = FILENAME; sub(/.*\//, "", b); miss[++nm] = b ":" line ": " txt }
}
function flushrow() { if (pend != "") { check(pendl, pend); pend = "" } }
FNR == 1 { flushrow(); fm = 0; code = 0; order[++nf] = FILENAME; if ($0 ~ /^---[ \t]*$/) fm = 1; next }
fm { if ($0 ~ /^---[ \t]*$/) fm = 0; next }
/^[ \t]*(```|~~~)/ { flushrow(); code = !code; next }
code { next }
/^[ \t]*\|[ \t:-]+\|[ \t|:-]*$/ { pend = ""; next }          # separator row: the pending row was a header
/^[ \t]*\|/ { flushrow(); pend = $0; pendl = FNR; next }
{ flushrow() }
/^[ \t]*- / { check(FNR, $0) }
END {
    flushrow()
    print "# Coverage of the generated rules"
    print ""
    for (i = 1; i <= nf; i++) { f = order[i]; n = f; sub(/.*\//, "", n)
        printf "- %s: %d/%d covered\n", n, cov[f] + 0, total[f] + 0 }
    print ""
    print "## Not covered"
    print ""
    if (nm == 0) print "(none)"
    for (i = 1; i <= nm; i++) print "- " miss[i]
}' "${FILES[@]}"
