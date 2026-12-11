#!/usr/bin/env bash
# Merge a proposal with the interview answers into a vault profile.
# Usage: build-profile.sh <proposal.json> [answers.json] [--with-ownership]
# answers.json (all keys optional):
#   { "language": "fr", "keepTypes": ["bug"], "aliases": {"note": "knowledge"},
#     "keepPrefixes": ["module"], "links": "markdown", "folders": {"inbox": "00-inbox"},
#     "dropStructure": [2, 5] }     (indexes into the proposal structure.rules to leave out)
# Prints the profile (schema: ../templates/vault-profile.schema.json).
# --with-ownership adds the "ownership" array, for render.sh only. Never write that to disk.
set -euo pipefail

PROP="${1:-}" ANS="${2:-}" WITH=""
[ -f "$PROP" ] || { echo "usage: build-profile.sh <proposal.json> [answers.json] [--with-ownership]" >&2; exit 2; }
if [ "$ANS" = "--with-ownership" ]; then WITH=1; ANS=""; fi
[ "${3:-}" = "--with-ownership" ] && WITH=1
ANSJSON=$( { [ -n "$ANS" ] && [ -f "$ANS" ] && cat "$ANS"; } || echo "{}" )

jq --argjson ans "$ANSJSON" --arg date "$(date +%F)" --arg with "$WITH" '
def uniq: reduce .[] as $x ([]; if index($x) then . else . + [$x] end);
$ans as $a
| . as $prop
| (.types.closed + ($a.keepTypes // []) | uniq) as $types
| ($a.aliases // {}) as $aliases
| if ($aliases | to_entries | any(.value as $v | $types | index($v) | not))
  then error("an alias target is not in the closed type list")
  else
  {
    generated: $date,
    version: 2,
    folders: ({inbox: null, knowledge: null, projects: null, journal: null, archive: null, hub: null}
              + .folders.roles + ($a.folders // {})),
    otherFolders: ([.folders.ownership[].name] - ([.folders.roles[] | select(. != null)])),
    frontmatter: (.frontmatter | {required, recommended} + (if .formats then {formats} else {} end)),
    types: $types,
    typeAliases: $aliases,
    tagPrefixes: (.tagPrefixes.reserved + ($a.keepPrefixes // []) | uniq),
    links: ($a.links // .links.preferred),
    capabilities: .capabilities
  }
  + (if .perType then {perType: (.perType | with_entries(select(.key as $t | $types | index($t))) | map_values({required: .fields.required, recommended: .fields.recommended, formats: (.formats // {})}))} else {} end)
  + (if .prefixVocab then {prefixVocab: .prefixVocab} else {} end)
  + (if .structure then {structure: ([.structure.rules | to_entries[] | select(.key as $k | ($a.dropStructure // []) | index($k) | not) | .value])} else {} end)
  + (["typeField","createdField","tagsPolicy","tagStyle","filenameStyle","archiveMirrorsRoot"] | map(. as $k | if ($prop[$k] != null) then {($k): $prop[$k]} else {} end) | add // {})
  + (if .maxDepth then {maxDepth: .maxDepth} else {} end)
  + (if .hubs then {hubs: .hubs} else {} end)
  + (if .journal then {journal: .journal} else {} end)
  + (if ($a.language // .language) != null then {language: ($a.language // .language)} else {} end)
  + (if $with == "1" then {ownership: .folders.ownership} else {} end)
  end
' "$PROP"
