#!/usr/bin/env bash
# Derive a conventions proposal from a scan. Mechanical, no judgement calls.
# Usage: propose.sh <scan.json> [--min-type N] [--min-prefix N] [--profile <vault-profile.json>]
# Prints one JSON object on stdout.
set -euo pipefail

SCAN="" MIN_TYPE=5 MIN_PREFIX=5 PROFILE=""
while [ $# -gt 0 ]; do
    case "$1" in
        --min-type) MIN_TYPE="${2:?}"; shift 2 ;;
        --min-prefix) MIN_PREFIX="${2:?}"; shift 2 ;;
        --profile) PROFILE="${2:?}"; shift 2 ;;
        -*) echo "unknown option: $1" >&2; exit 2 ;;
        *) SCAN="$1"; shift ;;
    esac
done
[ -f "$SCAN" ] || { echo "usage: propose.sh <scan.json> [--min-type N] [--min-prefix N] [--profile <path>]" >&2; exit 2; }

PRESET="$(dirname "${BASH_SOURCE[0]}")/../templates/preset-profile.json"
PROF='null'
[ -n "$PROFILE" ] && [ -f "$PROFILE" ] && PROF=$(jq -c . "$PROFILE")

jq \
    --argjson minType "$MIN_TYPE" --argjson minPrefix "$MIN_PREFIX" \
    --argjson profile "$PROF" --slurpfile preset "$PRESET" '
def top(m): to_entries | sort_by(-.value) | map(select(.value >= m)) | map(.key);
def tail(m): to_entries | sort_by(-.value) | map(select(.value < m)) | from_entries;
def best(f): (map(select((f) > 0)) | sort_by(-(f)) | first | .name) // null;
def pat($top; $d): $top + "/" + (if $d > 0 then (["<a>","<b>","<c>","<d>","<e>","<f>","<g>","<h>","<i>"][:$d] | join("/")) + "/" else "" end);
def norm: ascii_downcase | sub("^[0-9]+[ _.-]+"; "") | sub("^_+"; "") | gsub("[ _]+"; "-");
def union($b): reduce ((. + $b)[]) as $x ([]; if index($x) then . else . + [$x] end);

. as $s
| ($s.frontmatter.notesWithFrontmatter) as $nfm
| ($s.typeField // "type") as $typeField
| ($s.createdField // "created") as $createdField
| ($s.folders | map(select(.system | not) | select(.kind == null))) as $user
| ($s.folders | map(.name)) as $userNames

# --- derived proposal -------------------------------------------------------
| ($s.frontmatter.keys | to_entries
    | map(. + {pct: (if $nfm > 0 then .value / $nfm else 0 end)})) as $keys
| ($keys | map(select(.pct > 0.9 or (.key | IN("title", $typeField, "tags")) and .pct > 0.5)) | map(.key)) as $reqRaw
| (["title", $createdField, $typeField, "tags"] | map(select(. as $k | $reqRaw | index($k)))) as $reqHead
| ($reqHead + ($reqRaw - $reqHead)) as $required
| ($keys | map(select(.pct >= 0.4 and (.key | IN($required[]) | not))) | sort_by(-.value) | map(.key)) as $recommended

| (($s.types | top($minType)) as $closedRaw
   | ($profile.types // []) as $kept
   | ($closedRaw + ($kept | map(select(. as $t | $closedRaw | index($t) | not) | select(. as $t | $s.types[$t] != null)))) as $closed
   | { closed: $closed,
       tail: ($s.types | with_entries(select(.key as $k | $closed | index($k) | not))) }) as $types

| (($s.tagPrefixes | top($minPrefix)) as $resRaw
   | ($profile.tagPrefixes // []) as $kept
   | ($resRaw + ($kept | map(select(. as $p | $resRaw | index($p) | not) | select(. as $p | $s.tagPrefixes[$p] != null)))) as $res
   | { reserved: $res,
       tail: ($s.tagPrefixes | with_entries(select(.key as $k | $res | index($k) | not))) }) as $prefixes

# --- roles: everything comes from the scan, nothing from a name list -------------
| ($s.indexFiles.folder) as $pj
| ($s.journal.folder) as $jr
| ($s.hubs.folder) as $hub
| ($user | map(select(.name != $s.inbox.folder and .name != $s.archive.folder and .name != $pj and .name != $jr))
    | map(select(.notes > 0)) | sort_by(-.notes) | first | .name // null) as $kn

# --- v2: per-type fields, prefix vocabulary, observed structure ---------------
| ($s.perType // {}) as $pt
| ($types.closed | map(. as $t | ($pt[$t] // null) as $x
    | select($x != null and $x.notes >= $minType)
    | {key: $t, value: {
        notes: $x.notes,
        fields: {
          required: ($x.fields | to_entries | map(select(.value / $x.notes >= 0.9 and (.key | IN($required[]) | not))) | sort_by(-.value) | map(.key)),
          recommended: ($x.fields | to_entries | map(select(.value / $x.notes >= 0.4 and .value / $x.notes < 0.9 and (.key | IN($required[]) | not))) | sort_by(-.value) | map(.key))
        },
        formats: ($x.formats // {}) }}) | from_entries) as $perType0
| ($s.indexFiles // {}) as $ix
# index files of the projects folder often carry fields the child notes do not: fold them into their type
| (if $ix.indexType != null and $perType0[$ix.indexType] != null and ($ix.projectsWithIndex // 0) >= 3 then
     ($ix.indexFields | to_entries | map(select(.key | IN($required[]) | not) | . + {r: (.value / $ix.projectsWithIndex)})) as $f
     | ($perType0[$ix.indexType].fields.required | union($f | map(select(.r >= 0.9) | .key))) as $rq
     | $perType0 | .[$ix.indexType].fields.required = $rq
       | .[$ix.indexType].fields.recommended = ((.[$ix.indexType].fields.recommended | union($f | map(select(.r >= 0.4 and .r < 0.9) | .key))) - $rq)
   else $perType0 end) as $perType
| ($prefixes.reserved | map(. as $p | select($s.prefixVocab[$p] != null)
    | {key: $p, value: ($s.prefixVocab[$p] | to_entries | .[:6] | map(.key))}) | from_entries) as $prefixVocab
| ($user | map(.name) | map(select(. != $s.archive.folder))) as $rf
| ($s.structure | map(select(.name as $n | $rf | index($n)))) as $st
| ([ $st[] | . as $f | .indexByDepth | to_entries | sort_by(.key | tonumber)[]
     | select(.value.file != null and .value.with >= 3 and (.value.with / (.value.with + .value.without)) >= 0.8)
     | {folder: $f.name, kind: "index",
        rule: "\(if .value.without == 0 then "MUST" else "SHOULD" end) have `\(if .value.file == "<folder>.md" then "<folder>.md` (named after the folder)" else .value.file + "`" end) in each `\(pat($f.name; .key | tonumber))` folder",
        evidence: "observed: \(.value.with)/\(.value.with + .value.without) folders have \(.value.file)"} ]) as $rIndex
| ([ $st[] | . as $f | ($f.depthHistogram | to_entries) as $h
     | ($h | map(.value) | add // 0) as $tot
     | ($h | sort_by(-.value, (.key | tonumber)) | first // null) as $top
     | select($top != null and $f.maxDepth >= 2 and $top.value / $tot >= 0.6)
     | {folder: $f.name, kind: "depth",
        rule: "Notes of `\($f.name)/` sit in `\($f.dominantPattern)` folders",
        evidence: "observed: \($top.value)/\($tot) notes at that depth"} ]) as $rDepth
| ([ $st[] | . as $f | $f.recurringSubtrees[]
     | {folder: $f.name, kind: "subtree",
        rule: "Recurring sub-path: `\(.)/`",
        evidence: (if test("<year>") then "observed: one folder per year" else "observed: repeated under several parent folders" end)} ]) as $rTree
| ($s.hubs // {}) as $hb
| ($user | map(.name) | map(select(. as $n | ($hb.zones // []) | map(norm) | index($n | norm)))) as $covered
| ([ (if $hb.namePattern != null then
        {folder: $hb.folder, kind: "hub",
         rule: "Hub files MUST be named `\($hb.namePattern)` in `\($hb.folder)/`",
         evidence: "observed: \($hb.nameMatching)/\($hb.files) files match"} else empty end),
     (if ($covered | length) >= 3 then
        {folder: $hb.folder, kind: "hub",
         rule: "Each top-level folder SHOULD have a hub in `\($hb.folder)/`. Covered: \($covered | map("`\(.)`") | join(", "))",
         evidence: "observed: \($covered | length)/\($user | length) folders have a hub"} else empty end),
     (if ($hb.folder != null and $hb.dataviewBlocks > $hb.manualListLines) then
        {folder: $hb.folder, kind: "hub",
         rule: "Hubs use dataview queries, not manual lists",
         evidence: "observed: \($hb.dataviewBlocks) dataview blocks, \($hb.manualListLines) manual list lines"} else empty end) ]) as $rHub
| ($s.journal // {}) as $jrn
| ([ ($jrn.daily, $jrn.weekly) | select(. != null and .total > 0 and .matching / .total >= 0.9)
     | {folder: $jrn.folder, kind: "journal",
        rule: "\(if (.pattern | test("^YYYY-?W")) or (.pattern | test("^[Ww]eek")) then "Weekly" else "Daily" end) logs: `\(.folder)/\(.pattern)`",
        evidence: "observed: \(.matching)/\(.total) files match"} ]) as $rJournal
| ($s.templates // {}) as $tp
| ([ if $tp.folder != null and $tp.count > 0 then
       {folder: $tp.folder, kind: "templates",
        rule: (if $tp.templater then "Templates in `\($tp.folder)/` use Templater syntax (`<% %>`)" else "Templates in `\($tp.folder)/` are plain notes, no Templater syntax" end),
        evidence: "observed: \($tp.count) template files"} else empty end ]) as $rTpl
| (if $s.noteCount < 20 then {} else {
    perType: $perType,
    prefixVocab: $prefixVocab,
    structure: { rules: ($rIndex + $rDepth + $rTree + $rHub + $rJournal + $rTpl) },
    maxDepth: ([($st | map(.maxDepth) | max // 0), 3] | max),
    hubs: { folder: $hb.folder, namePattern: $hb.namePattern, dataview: (($hb.dataviewBlocks // 0) > ($hb.manualListLines // 0)) },
    journal: { daily: ($jrn.daily.pattern // null), weekly: ($jrn.weekly.pattern // null) }
  } end) as $v2

# --- policies read from the counts ---------------------------------------------
| (($s.tags.frontmatter // 0) + ($s.tags.inline // 0)) as $tagTotal
| ($s.noteCount // 0) as $nn
| {
    preset: false,
    typeField: $typeField,
    createdField: $createdField,
    tagsPolicy: (if $tagTotal == 0 or ($s.tags.inline / $tagTotal) < 0.05 then "frontmatter-only" else "mixed" end),
    tagStyle: (if $tagTotal > 0 and ($s.tags.kebab / $tagTotal) >= 0.9 then "kebab" else "mixed" end),
    filenameStyle: (if $nn > 0 and ($s.naming.kebabCase / $nn) >= 0.7 then "kebab"
                    elif $nn > 0 and ($s.naming.withSpaces / $nn) >= 0.7 then "spaces" else "mixed" end),
    archiveMirrorsRoot: ($s.archive.mirrorsRoot // false),
    frontmatter: { required: $required, recommended: $recommended, formats: ($s.frontmatter.formats // {}) },
    types: $types,
    tagPrefixes: $prefixes,
    folders: {
        ownership: ($s.folders | map(select(.name | startswith(".") | not)) | map({name, notes, description: ""})),
        roles: { inbox: $s.inbox.folder, archive: $s.archive.folder, knowledge: $kn,
                 projects: $pj, journal: $jr, hub: $hub,
                 assets: $s.assets.folder, templates: $s.templates.folder }
    },
    links: { preferred: (if $s.links.markdownLinks > $s.links.wikilinks then "markdown" else "wikilink" end) }
  } as $derived
| ($derived + $v2) as $derived

# --- preset for tiny vaults -------------------------------------------------

| (if $s.noteCount < 20 then ($preset[0] + {preset: true}) else $derived end) as $p

# --- gaps and diff ----------------------------------------------------------
| ($s.quality // {}) as $q
| ( [ (if ($q.notesWithoutFrontmatter // 0) > 0 then "\($q.notesWithoutFrontmatter) notes without frontmatter" else empty end),
      (if ($q.notesWithoutType // 0) > 0 then "\($q.notesWithoutType) notes with frontmatter but no type" else empty end),
      (if ($q.notesWithBadTags // 0) > 0 then "\($q.notesWithBadTags) notes with tags containing uppercase, spaces or wikilinks" else empty end) ]
  ) as $qgaps
| (if $profile == null then null else
    { types: { added: ($s.types | keys | map(select(. as $t | ($profile.types // []) | index($t) | not) | select(. as $t | ($profile.typeAliases // {})[$t] == null))),
               removed: (($profile.types // []) | map(select(. as $t | $s.types[$t] == null))) },
      tagPrefixes: { added: ($s.tagPrefixes | to_entries | map(select(.value >= $minPrefix and (.key as $k | ($profile.tagPrefixes // []) | index($k) | not)) | .key)),
                     removed: (($profile.tagPrefixes // []) | map(select(. as $t | $s.tagPrefixes[$t] == null))) },
      folders: { added: ($userNames - ([($profile.folders // {}) | to_entries[] | .value | select(. != null)] + ($profile.otherFolders // []))),
                 removed: ([($profile.folders // {}) | to_entries[] | .value | select(. != null)] | map(select(. as $f | $s.folders | map(.name) | index($f) | not))) } }
  end) as $diff
| ( if $diff == null then [] else
    [ ($diff.types.added[] | "type \"\(.)\" used by \($s.types[.]) notes, missing from the profile"),
      ($diff.tagPrefixes.added[] | "prefix \"\(.)/\" used \($s.tagPrefixes[.]) times, not reserved in the profile"),
      ($diff.folders.added[] | "folder \"\(.)\" not in the profile"),
      ($diff.folders.removed[] | "folder \"\(.)\" in the profile no longer exists") ]
    end ) as $dgaps

| $p + {
    language: ($profile.language // null),
    capabilities: { qmd: $s.prerequisites.qmd, rg: $s.prerequisites.rg, dataview: $s.obsidian.hasDataview },
    gaps: ($dgaps + $qgaps)
  } + (if $diff == null then {} else {diff: $diff} end)
' "$SCAN"
