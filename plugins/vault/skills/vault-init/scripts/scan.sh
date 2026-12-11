#!/usr/bin/env bash
# Read-only scan of an Obsidian vault. Prints ONE JSON object on stdout.
# Usage: scan.sh <vault_path> [--json]
# Needs: bash, jq, find, awk (POSIX awk is enough). No python.
#
# Nothing here is specific to one vault: folder roles, the type field, hub and journal
# patterns, index files and tag policy are all inferred from what the vault contains.
# Stats (frontmatter, types, tags, links, naming) skip notes under dot-folders and under the
# detected templates and assets folders. Those notes still show up in `folders`.
set -euo pipefail

VAULT="${1:-}"
[ -n "$VAULT" ] && [ -d "$VAULT" ] || { echo "usage: scan.sh <vault_path> [--json]" >&2; exit 2; }
VAULT="${VAULT%/}"
cd "$VAULT"

EV=$(mktemp)
trap 'rm -f "$EV"' EXIT

has() { command -v "$1" >/dev/null 2>&1 && echo true || echo false; }

# One awk pass over all notes (xargs batches the files). Emits TSV events, ids are file paths:
#   N top sub name dotfolder hasfm wikilinks mdlinks "" dataview 0 badtags dir mdlistlines
#     tplLtPct id tplBraces tagsFm tagsInline tagsKebab cand1..cand5   (cand = values of the
#     type-field candidates type, kind, category, class, note-type)
#   T id key fmt     frontmatter key of a note and its value format (date, list, string, empty)
#   I id top key     frontmatter key of top/<sub>/<index-like file>
#   P id prefix val  tag prefix (before the first "/") and value, frontmatter and inline
#   F id             free tag (no "/")
find . \( -name .obsidian -o -name .git -o -name .trash -o -name node_modules \) -prune -o \
    -type f -name '*.md' -print0 |
LC_ALL=C xargs -0 awk -v q="'" '
function reset(   i) {
    infm = 0; hasfm = 0; intags = 0; infence = 0
    wl = 0; ml = 0; dv = 0; bad = 0
    nkeys = 0; npre = 0; nfree = 0; mll = 0; tpl = 0; tpl2 = 0; lastk = 0
    tfm = 0; tinl = 0; tkeb = 0
    for (i = 1; i <= 5; i++) cv[i] = ""
}
function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
function unquote(s) {
    s = trim(s)
    if (substr(s, 1, 1) == "\"" || substr(s, 1, 1) == q) s = substr(s, 2)
    if (substr(s, length(s), 1) == "\"" || substr(s, length(s), 1) == q) s = substr(s, 1, length(s) - 1)
    return trim(s)
}
function addtag(t, inl,   i) {
    t = unquote(t); sub(/^#/, "", t)
    if (t == "") return
    if (!inl && (t ~ /^\[\[/ || t ~ /[ \t]/ || t ~ /[A-Z]/)) bad = 1
    if (t ~ /^\[\[/) return
    if (inl) tinl++; else tfm++
    if (t ~ /^[a-z0-9]+([\/-][a-z0-9]+)*$/) tkeb++
    i = index(t, "/")
    if (i > 1) { pre[++npre] = substr(t, 1, i - 1); val[npre] = substr(t, i + 1) }
    else nfree++
}
function flush(   i, n, parts, top, subd, base, dot, dir, lb) {
    if (file == "") return
    n = split(file, parts, "/")           # ./top/sub/.../name.md
    top = (n > 2) ? parts[2] : ""
    subd = (n > 3) ? parts[3] : ""
    base = parts[n]
    dir = ""
    for (i = 2; i < n; i++) dir = dir (i > 2 ? "/" : "") parts[i]
    dot = (top ~ /^\./) ? 1 : 0
    printf "N\t%s\t%s\t%s\t%d\t%d\t%d\t%d\t\t%d\t0\t%d\t%s\t%d\t%d\t%s\t%d\t%d\t%d\t%d\t%s\t%s\t%s\t%s\t%s\n", top, subd, base, dot, hasfm, wl, ml, dv, bad, dir, mll, tpl, file, tpl2, tfm, tinl, tkeb, cv[1], cv[2], cv[3], cv[4], cv[5]
    if (!dot) {
        lb = tolower(base)
        for (i = 1; i <= nkeys; i++) {
            printf "T\t%s\t%s\t%s\n", file, keys[i], kfmt[i]
            if (n == 4 && (lb == "index.md" || lb == "readme.md" || lb == "_index.md" || lb == tolower(parts[3]) ".md")) printf "I\t%s\t%s\t%s\n", file, top, keys[i]
        }
        for (i = 1; i <= npre; i++) printf "P\t%s\t%s\t%s\n", file, pre[i], val[i]
        for (i = 1; i <= nfree; i++) printf "F\t%s\n", file
    }
}
function count_wiki(line,   i) {
    while ((i = index(line, "[[")) > 0) { wl++; line = substr(line, i + 2) }
}
function count_md(line,   s) {
    while (match(line, /\]\([^)]+\)/)) {
        s = substr(line, RSTART, RLENGTH)
        line = substr(line, RSTART + RLENGTH)
        if (s ~ /^\]\((https?:|mailto:|#|data:)/) continue
        if (tolower(s) ~ /\.(png|jpe?g|gif|svg|webp|pdf|mp4|excalidraw)(#[^)]*)?\)$/) continue
        ml++
    }
}
function parse_fm(line,   k, v, u, vv, arr, n, j) {
    if (match(line, /^[A-Za-z_][A-Za-z0-9_-]*:/)) {
        k = substr(line, 1, RLENGTH - 1)
        v = trim(substr(line, RLENGTH + 1))
        intags = 0
        keys[++nkeys] = k
        lastk = nkeys
        u = unquote(v)
        if (v == "") kfmt[nkeys] = "empty"
        else if (v ~ /^\[\[/) kfmt[nkeys] = "string"
        else if (v ~ /^\[/) kfmt[nkeys] = "list"
        else if (u ~ /^[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]/) kfmt[nkeys] = "date"
        else kfmt[nkeys] = "string"
        if (k in cand && v !~ /^\[/) { vv = v; sub(/[ \t]+#.*$/, "", vv); vv = unquote(vv); gsub(/\t/, " ", vv); cv[cand[k]] = vv }
        if (k == "tags") {
            if (v ~ /^\[/) { sub(/^\[/, "", v); sub(/\][ \t]*$/, "", v) }
            if (v != "") {
                n = split(v, arr, ",")
                for (j = 1; j <= n; j++) addtag(arr[j], 0)
            } else intags = 1
        }
    } else if (match(line, /^[ \t]*-[ \t]+/)) {
        if (lastk > 0 && kfmt[lastk] == "empty") kfmt[lastk] = "list"
        if (intags) addtag(substr(line, RLENGTH + 1), 0)
    }
}
BEGIN { file = ""; cand["type"] = 1; cand["kind"] = 2; cand["category"] = 3; cand["class"] = 4; cand["note-type"] = 5 }
FNR == 1 { flush(); reset(); file = FILENAME }
{
    sub(/\r$/, "")
    if (!tpl && index($0, "<%") > 0) tpl = 1
    if (!tpl2 && index($0, "{{") > 0) tpl2 = 1
    if (FNR == 1 && $0 ~ /^---[ \t]*$/) { infm = 1; hasfm = 1; next }
    if (infm) {
        if ($0 ~ /^(---|\.\.\.)[ \t]*$/) { infm = 0; intags = 0; next }
        if (FNR <= 60) { parse_fm($0); next }
        infm = 0; intags = 0
    }
    count_wiki($0); count_md($0)
    if (!infence && $0 ~ /^-[ \t]+\[/ && $0 !~ /^-[ \t]+\[[ xX]\]/) mll++
    if ($0 ~ /^[ \t]*(```|~~~)/) {
        if (!infence && $0 ~ /^[ \t]*```+dataview/) dv++
        infence = !infence
        next
    }
    if (!infence && index($0, "#") > 0) {
        line = $0
        while (match(line, /(^|[ \t])#[A-Za-z][A-Za-z0-9_\/-]*/)) {
            t = substr(line, RSTART, RLENGTH); line = substr(line, RSTART + RLENGTH)
            sub(/^[ \t]*#/, "", t); sub(/[\/-]+$/, "", t)
            if (t == "") continue
            addtag(t, 1)
        }
    }
}
END { flush() }
' > "$EV"

# Non-markdown files per top-level folder (assets detection)
NONMD=$(find . \( -name .obsidian -o -name .git -o -name .trash -o -name node_modules \) -prune -o \
    -type f ! -name '*.md' -print | awk -F/ 'NF > 2 { c[$2]++ } END { for (k in c) printf "%s\t%d\n", k, c[k] }' |
    jq -R 'split("\t") | {key: .[0], value: (.[1] | tonumber)}' | jq -s 'from_entries')
DIRS=$(find . -mindepth 1 -maxdepth 1 -type d -printf '%f\n' |
    grep -vxE '\.obsidian|\.git|\.trash|node_modules' | sort | jq -R . | jq -s .)
PLUGINS='[]'
[ -f .obsidian/community-plugins.json ] && PLUGINS=$(jq -c 'if type == "array" then . else [] end' .obsidian/community-plugins.json 2>/dev/null || echo '[]')

jq -nR \
    --arg vault "$VAULT" --arg date "$(date +%F)" \
    --argjson dirs "$DIRS" --argjson plugins "$PLUGINS" --argjson nonmd "$NONMD" \
    --argjson node "$(has node)" --argjson qmd "$(has qmd)" --argjson rg "$(has rg)" '
def tally: group_by(.) | map({key: .[0], value: length}) | sort_by(-.value) | from_entries;
def stail: group_by(.) | map({key: (.[0] | tostring), value: length}) | from_entries;
def stem: sub("\\.md$"; "");
def norm: ascii_downcase | sub("^[0-9]+[ _.-]+"; "") | sub("^_+"; "") | gsub("[ _]+"; "-");
def ph: ["<a>","<b>","<c>","<d>","<e>","<f>","<g>","<h>","<i>"];
def pat($top; $d): $top + "/" + (if $d > 0 then (ph[:$d] | join("/")) + "/" else "" end);
def isyear: test("^(19|20)[0-9]{2}$");
def anc: split("/") | . as $s | [range(2; length + 1) as $n | $s[:$n] | join("/")];
def firstkey: to_entries | first | .key;
def fam:
  . as $b
  | if test("^[0-9]{4}-[0-9]{2}-[0-9]{2}\\.md$") then {k: "d", p: "YYYY-MM-DD.md"}
    elif test("^[0-9]{4}-[0-9]{2}-[0-9]{2}[ _-].+\\.md$") then {k: "d", p: "YYYY-MM-DD\(capture("^[0-9]{4}-[0-9]{2}-[0-9]{2}(?<s>[ _-])").s)<text>.md"}
    elif test("^[0-9]{8}\\.md$") then {k: "d", p: "YYYYMMDD.md"}
    elif test("^[0-9]{8}[ _-].+\\.md$") then {k: "d", p: "YYYYMMDD\(capture("^[0-9]{8}(?<s>[ _-])").s)<text>.md"}
    elif test("^[0-9]{4}-?[Ww][0-9]{2}\\.md$") then {k: "w", p: "YYYY-Www.md"}
    elif test("^[0-9]{4}-?[Ww][0-9]{2}[ _-].+\\.md$") then {k: "w", p: "YYYY-Www\(capture("^[0-9]{4}-?[Ww][0-9]{2}(?<s>[ _-])").s)<text>.md"}
    elif test("^[Ww]eek[ _-]?[0-9]+.*\\.md$") then (capture("^(?<w>[Ww]eek)(?<s>[ _-]?)") | {k: "w", p: "\(.w)\(.s)<n>.md"})
    else null end;

[inputs | split("\t")] as $r
| ($r | map(select(.[0] == "N"))) as $N0
| ($N0 | map(select(.[4] == "0"))) as $nd
| ($nd | map(.[1]) | unique | map(select(. != ""))) as $tops
| ($dirs + $tops | unique) as $names
| ($names | map(select(startswith(".") | not))) as $names
| ($nd | group_by(.[1]) | map({key: .[0][1], value: .}) | from_entries) as $byTop

# --- detect templates, assets, hubs -------------------------------------------------------
| ($names | map(select(test("template"; "i"))) | first) as $tplByName
| ($names | map(. as $n | ($byTop[$n] // []) as $x | select(($x | length) >= 2 and (($x | map(select(.[14] == "1" or .[16] == "1")) | length) / ($x | length)) >= 0.5)) | first) as $tplBySyntax
| ($tplByName // $tplBySyntax) as $tplF
| ($names | map(. as $n | ($nonmd[$n] // 0) as $nm | (($byTop[$n] // []) | length) as $md
        | select($n != $tplF and $nm >= 3 and $nm / ($nm + $md) >= 0.8) | {n: $n, nm: $nm}) | sort_by(-.nm) | first | .n // null) as $assetsF
| ($names | map(select(norm | test("^(hubs?|mocs?|maps?)$"))) | first) as $hubByName
| ($names | map(. as $n | select($n != $tplF and $n != $assetsF) | {n: $n, dv: (($byTop[$n] // []) | map(.[9] | tonumber) | add // 0)})
    | map(select(.dv >= 3)) | sort_by(-.dv) | first | .n // null) as $hubByDv
| ($hubByName // $hubByDv) as $hubF
| ([$tplF, $assetsF] | map(select(. != null)) | map({key: ., value: true}) | from_entries) as $exclTop
| ($nd | map(select($exclTop[.[1]] | not))) as $S0
| ($S0 | map(select(.[5] == "1"))) as $FM0

# --- type field and created field -----------------------------------------------------------
| (["type", "kind", "category", "class", "note-type"]) as $cands
| ($FM0 | length) as $nfm0
| ([range(0; 5) as $i | $cands[$i] as $name
    | ($FM0 | map(.[20 + $i]) | map(select(. != ""))) as $v
    | ($v | tally) as $t
    | select($nfm0 > 0 and ($v | length) / $nfm0 >= 0.5 and ($t | length) <= 30 and (($t | to_entries | first | .value) / $nfm0) >= 0.1)
    | {i: $i, name: $name}] | first // {i: 0, name: "type"}) as $tf
| ($S0 | map(. as $x | .[8] = $x[20 + $tf.i])) as $S
| ($S | map(select(.[5] == "1"))) as $FM
| ($S | map({key: .[15], value: true}) | from_entries) as $ok
| ($S | map({key: .[15], value: .[8]}) | from_entries) as $typeOf
| ($r | map(select(.[0] == "T" and $ok[.[1]]))) as $T
| ($T | map(.[2]) | tally) as $keyCount
| (["created", "date", "created_at", "date-created"] | map(select(. as $k | $nfm0 > 0 and (($keyCount[$k] // 0) / $nfm0) >= 0.5)) | first // "created") as $createdField

| ($S | map(.[8]) | map(select(. != ""))) as $types
| ($S | map(select(.[8] != "")) | group_by(.[8]) | map({key: .[0][8], value: length}) | from_entries) as $tcount
| ($T | map(. + [$typeOf[.[1]]]) | map(select(.[4] != ""))) as $TT
| ($TT | group_by(.[4]) | map(
    . as $g | $g[0][4] as $ty
    | { key: $ty,
        value: {
          notes: ($tcount[$ty] // 0),
          fields: ($g | map(.[2]) | tally),
          formats: ($g | group_by(.[2]) | map({key: .[0][2],
              value: (map(.[3]) | map(select(. != "empty")) | (if length == 0 then "string" else tally | firstkey end))}) | from_entries)
        } }) | from_entries) as $perType
| ($T | group_by(.[2]) | map({key: .[0][2], value: (map(.[3]) | map(select(. != "empty")) | (if length == 0 then "string" else tally | firstkey end))}) | from_entries) as $gformats
| ($r | map(select(.[0] == "P" and $ok[.[1]])) | group_by(.[2]) | map({key: .[0][2], value: (map(.[3]) | tally | to_entries | .[:12] | from_entries)}) | from_entries) as $prefixVocab
| ($r | map(select(.[0] == "P" and $ok[.[1]]))) as $PR

# --- folders -------------------------------------------------------------------------------
| ($nd | map(.[1]) | unique) as $_x
| ($names | map(. as $d
    | ($N0 | map(select(.[1] == $d))) as $in
    | ($S | map(select(.[1] == $d))) as $sin
    | { name: $d,
        notes: ($in | length),
        system: ($d | test("^[._]")),
        kind: (if $d == $hubF then "hub" elif $d == $assetsF then "assets" elif $d == $tplF then "templates" else null end),
        types: ($sin | map(.[8]) | map(select(. != "")) | tally),
        dataview: ($in | map(.[9] | tonumber) | add // 0) })
  | sort_by(-.notes)) as $folders
| ($folders | map(select(.name | norm | test("^(inbox|capture)$"))) | first | .name // null) as $inbox
| ($folders | map(select(.name | norm | test("^(archive|archives|zz-archive)$"))) | first | .name // null) as $archiveF
| ($folders | map(select(.system | not) | select(.kind == null) | .name)) as $ufold

# --- structure ------------------------------------------------------------------------------
| ($ufold | map(. as $f
    | ($S | map(select(.[1] == $f))) as $in
    | ($in | map((.[12] | split("/") | length) - 1)) as $dp
    | ($in | group_by(.[12]) | map({key: .[0][12], value: map(.[3])}) | from_entries) as $files
    | ($in | map(.[12]) | unique | map(anc) | add // [] | unique) as $dd
    | ($dd | map(. as $d | ($d | split("/") | last | ascii_downcase) as $leaf
          | {d: $d, idx: (($files[$d] // []) | map(select((ascii_downcase) as $l | $l == "index.md" or $l == "readme.md" or $l == "_index.md" or $l == ($leaf + ".md"))) | first)})) as $dx
    | ($dp | stail) as $hist
    | (if ($hist | length) == 0 then 0 else ($hist | to_entries | sort_by(-.value, (.key | tonumber)) | first | .key | tonumber) end) as $dom
    | ($dd | map(split("/") | . as $s | ([range(0; length) | select($s[.] | isyear)] | first) as $i
          | select($i != null) | {g: (($s[:$i] + ["<year>"]) | join("/")), raw: ($s[:($i + 1)] | join("/"))})
        | group_by(.g) | map(select((map(.raw) | unique | length) >= 2) | .[0].g)) as $years
    | ($dd | map(split("/") | select(length >= 3 and (.[-1] | isyear | not))
          | {g: (pat($f; length - 2) + .[-1]), p: (.[:-1] | join("/"))})
        | group_by(.g) | map({g: .[0].g, n: (map(.p) | unique | length)}) | map(select(.n >= 3))
        | sort_by(-.n) | .[:4] | map(.g)) as $rep
    | { name: $f,
        maxDepth: ($dp | max // 0),
        depthHistogram: $hist,
        dominantPattern: pat($f; $dom),
        indexByDepth: ($dx | group_by((.d | split("/") | length) - 1)
            | map({key: ((.[0].d | split("/") | length) - 1 | tostring),
                   value: {with: (map(select(.idx != null)) | length),
                           without: (map(select(.idx == null)) | length),
                           file: (map(.idx | select(. != null) | if (ascii_downcase | IN("index.md", "readme.md", "_index.md")) then . else "<folder>.md" end) | (if length == 0 then null else (tally | firstkey) end))}}) | from_entries),
        recurringSubtrees: ($years + $rep) }
    | .subfoldersWithIndex = {with: (.indexByDepth["1"].with // 0), without: (.indexByDepth["1"].without // 0)})) as $structure
| ($structure | map(select((.indexByDepth["1"].with // 0) >= 3 and ((.indexByDepth["1"].with) / ((.indexByDepth["1"].with) + (.indexByDepth["1"].without))) >= 0.8)
        | select(.name | norm | test("^(inbox|capture|archive|archives|zz-archive)$") | not))
    | sort_by(-.indexByDepth["1"].with) | first | .name // null) as $pjF

# --- hubs ------------------------------------------------------------------------------------
| ($S | map(select($hubF != null and .[1] == $hubF))) as $hubN
| ($N0 | map(select($hubF != null and .[1] == $hubF))) as $hubAll
| ($hubAll | map(.[3] | stem)) as $stems
| ($stems | length) as $nh
| ([$stems[] | capture("^(?<p>[^-_ ]+[-_ ])(?<r>.+)$")? | .p] | (if length == 0 then {} else tally end)) as $pfx
| ([$stems[] | capture("^.+(?<s>[-_ ][^-_ ]+)$")? | .s] | (if length == 0 then {} else tally end)) as $sfx
| (($pfx | to_entries | first) // {key: null, value: 0}) as $bp
| (($sfx | to_entries | first) // {key: null, value: 0}) as $bs
| (if $nh >= 3 and $bp.value >= $bs.value and $bp.value / $nh >= 0.8 then {kind: "prefix", v: $bp.key, n: $bp.value}
   elif $nh >= 3 and $bs.value / $nh >= 0.8 then {kind: "suffix", v: $bs.key, n: $bs.value}
   else null end) as $hp

# --- journal (generic: date-named files in a folder at depth <= 2) ---------------------------
| ($S | map(select(.[1] != "" and (.[12] | split("/") | length) <= 2)) | group_by(.[12])
    | map(select(length >= 3) | {dir: .[0][12], top: .[0][1], n: length, f: map(.[3] | fam)})
    | map(select((.top | norm | test("^(archive|archives|zz-archive)$") | not)
                 and ((.f | map(select(. != null)) | length) / .n) >= 0.8))) as $jdirs
| ([$jdirs[] | . as $d | ("d", "w") as $k
    | ($d.f | map(select(. != null and .k == $k) | .p)) as $ps
    | select(($ps | length) > 0)
    | ($ps | tally | to_entries | first) as $b
    | {k: $k, folder: $d.dir, top: $d.top, pattern: $b.key, matching: $b.value, total: $d.n}]) as $jc
| ($jc | map(select(.k == "d")) | sort_by(-.matching) | first) as $jd
| ($jc | map(select(.k == "w")) | sort_by(-.matching) | first) as $jw
| ($S | map(.[17] | tonumber) | add // 0) as $tfm
| ($S | map(.[18] | tonumber) | add // 0) as $tinl
| ($S | map(.[19] | tonumber) | add // 0) as $tkeb

# --- projects index files ------------------------------------------------------------------------
| ($r | map(select(.[0] == "I" and $ok[.[1]] and $pjF != null and .[2] == $pjF))) as $I
| ($S | map(select($pjF != null and .[1] == $pjF and .[2] != ""))) as $pjN
| ($structure | map(select(.name == $pjF)) | first) as $pjS

# --- archive mirror ------------------------------------------------------------------------------
| ($N0 | map(select($archiveF != null and .[1] == $archiveF and .[2] != "") | .[2]) | unique) as $asubs
| ($names | map(select(. != $archiveF) | norm)) as $tnorm
| ($asubs | map(select(norm | IN($tnorm[])))) as $amir

| {
    vaultPath: $vault,
    scannedAt: $date,
    noteCount: ($S | length),
    typeField: $tf.name,
    createdField: $createdField,
    folders: $folders,
    frontmatter: {
        keys: ($T | map(.[2]) | tally),
        formats: $gformats,
        notesWithFrontmatter: ($FM | length)
    },
    types: ($types | tally),
    perType: $perType,
    tagPrefixes: ($PR | map(.[2]) | tally),
    prefixVocab: $prefixVocab,
    freeTags: ($r | map(select(.[0] == "F" and $ok[.[1]])) | length),
    tags: { frontmatter: $tfm, inline: $tinl, kebab: $tkeb },
    links: {
        wikilinks: ($S | map(.[6] | tonumber) | add // 0),
        markdownLinks: ($S | map(.[7] | tonumber) | add // 0),
        notesWithoutOutgoing: ($S | map(select((.[6] | tonumber) + (.[7] | tonumber) == 0)) | length)
    },
    naming: {
        kebabCase: ($S | map(.[3] | stem | select(test("^[a-z0-9]+(-[a-z0-9]+)*$"))) | length),
        withSpaces: ($S | map(.[3] | select(test(" "))) | length),
        withUppercase: ($S | map(.[3] | select(test("[A-Z]"))) | length)
    },
    quality: {
        notesWithoutFrontmatter: ($S | map(select(.[5] == "0")) | length),
        notesWithoutType: ($FM | map(select(.[8] == "")) | length),
        notesWithBadTags: ($S | map(select(.[11] == "1")) | length)
    },
    obsidian: {
        communityPlugins: $plugins,
        hasDataview: ($plugins | index("dataview") != null),
        hasTemplater: ($plugins | index("templater-obsidian") != null)
    },
    inbox: {
        folder: $inbox,
        count: (if $inbox != null then ($folders | map(select(.name == $inbox).notes) | first) else 0 end)
    },
    archive: { folder: $archiveF, subfolders: ($asubs | length), mirrorsRoot: (($asubs | length) > 0 and (($amir | length) / ($asubs | length)) >= 0.6) },
    templates: {
        folder: $tplF,
        count: (if $tplF != null then ($N0 | map(select(.[1] == $tplF)) | length) else 0 end),
        templater: ($N0 | any($tplF != null and .[1] == $tplF and .[14] == "1"))
    },
    assets: { folder: $assetsF, files: (if $assetsF != null then $nonmd[$assetsF] else 0 end) },
    structure: $structure,
    hubs: {
        folder: $hubF,
        files: ($nh),
        namePattern: (if $hp == null then null elif $hp.kind == "prefix" then "\($hp.v)<zone>.md" else "<zone>\($hp.v).md" end),
        nameMatching: ($hp.n // 0),
        zones: (if $hp == null then [] else ($stems | map(if $hp.kind == "prefix" then (select(startswith($hp.v)) | .[($hp.v | length):]) else (select(endswith($hp.v)) | .[:(length - ($hp.v | length))]) end) | sort) end),
        dataviewBlocks: ($hubAll | map(.[9] | tonumber) | add // 0),
        manualListLines: ($hubAll | map(.[13] | tonumber) | add // 0)
    },
    journal: {
        folder: ($jd.top // $jw.top // null),
        daily: (if $jd == null then null else {folder: $jd.folder, pattern: $jd.pattern, matching: $jd.matching, total: $jd.total} end),
        weekly: (if $jw == null then null else {folder: $jw.folder, pattern: $jw.pattern, matching: $jw.matching, total: $jw.total} end)
    },
    indexFiles: {
        folder: $pjF,
        file: ($pjS.indexByDepth["1"].file // null),
        projectsWithIndex: ($pjS.indexByDepth["1"].with // 0),
        projectsTotal: (($pjS.indexByDepth["1"].with // 0) + ($pjS.indexByDepth["1"].without // 0)),
        indexType: ($I | map(.[1]) | unique | map($typeOf[.]) | map(select(. != null and . != "")) | (if length == 0 then null else (tally | firstkey) end)),
        indexFields: ($I | map(.[3]) | tally)
    },
    prerequisites: { node: $node, qmd: $qmd, rg: $rg, jq: true }
}' < "$EV"
