#!/usr/bin/env bash
# Structure check of a vault profile against templates/vault-profile.schema.json (jq, no validator needed).
# Usage: validate-profile.sh <vault-profile.json>
# Prints "ok" and exits 0 when valid. Prints one problem per line and exits 1 otherwise.
set -euo pipefail

F="${1:-}"
[ -f "$F" ] || { echo "usage: validate-profile.sh <vault-profile.json>" >&2; exit 2; }

jq -e . "$F" >/dev/null 2>&1 || { echo "not valid JSON or empty: $F"; exit 1; }
PROBLEMS=$(jq -r '
def strs: type == "array" and all(.[]; type == "string");
def nstr: . == null or type == "string";
. as $p
| [
  (if type != "object" then "profile is not an object" else empty end),
  (if ((.generated // "") | test("^[0-9]{4}-[0-9]{2}-[0-9]{2}$") | not) then "generated must be YYYY-MM-DD" else empty end),
  (if (.version | IN(1, 2) | not) then "version must be 1 or 2" else empty end),
  (if (.folders | type) != "object" then "folders must be an object"
   else (["inbox","knowledge","projects","journal","archive","hub"][] as $k
         | if (.folders | has($k) | not) or (.folders[$k] | nstr | not) then "folders.\($k) must be a string or null" else empty end) end),
  (if (.frontmatter.required | strs | not) then "frontmatter.required must be a string array" else empty end),
  (if (.frontmatter.recommended | strs | not) then "frontmatter.recommended must be a string array" else empty end),
  (if (.types | strs | not) or ((.types // []) | length) == 0 then "types must be a non-empty string array" else empty end),
  (if ((.typeAliases // {}) | type) != "object" then "typeAliases must be an object"
   else ((.typeAliases // {}) | to_entries[]
         | if (.value | type) != "string" then "typeAliases.\(.key) must be a string"
           elif (.value as $v | ($p.types // []) | index($v)) == null then "typeAliases.\(.key) points to \(.value), which is not in types"
           else empty end) end),
  (if (.tagPrefixes | strs | not) then "tagPrefixes must be a string array" else empty end),
  (if has("otherFolders") and (.otherFolders | strs | not) then "otherFolders must be a string array" else empty end),
  (if (.links | IN("markdown", "wikilink") | not) then "links must be markdown or wikilink" else empty end),
  (if has("language") and (.language | type) != "string" then "language must be a string" else empty end),
  (if (.capabilities | type) != "object" or ([.capabilities.qmd, .capabilities.rg, .capabilities.dataview] | all(type == "boolean") | not)
   then "capabilities.qmd/rg/dataview must be booleans" else empty end),
  (if has("perType") then (if (.perType | type) != "object" then "perType must be an object" else (.perType | to_entries[] | if (.value | type) != "object" or ((.value.required | strs) and (.value.recommended | strs) | not) then "perType.\(.key) needs required and recommended string arrays" else empty end) end) else empty end),
  (if has("prefixVocab") and ((.prefixVocab | type) != "object" or ([.prefixVocab[] | strs] | all | not)) then "prefixVocab must map prefixes to string arrays" else empty end),
  (if has("structure") then (if (.structure | type) != "array" then "structure must be an array" else (.structure | to_entries[] | if (.value | type) != "object" or ((.value.folder | nstr) and (.value.rule | type) == "string" and (.value.evidence | type) == "string" | not) then "structure[\(.key)] needs folder, rule and evidence" else empty end) end) else empty end),
  (if has("maxDepth") and ((.maxDepth | type) != "number" or .maxDepth < 1 or .maxDepth != (.maxDepth | floor)) then "maxDepth must be a positive integer" else empty end),
  (if has("hubs") and ((.hubs | type) != "object" or ((.hubs.folder | nstr) and (.hubs.namePattern | nstr) | not)) then "hubs must be an object with folder and namePattern" else empty end),
  (if has("journal") and ((.journal | type) != "object" or ((.journal.daily | nstr) and (.journal.weekly | nstr) | not)) then "journal must be an object with daily and weekly patterns" else empty end),
  (["typeField","createdField"][] as $k | if has($k) and (.[$k] | type) != "string" then "\($k) must be a string" else empty end),
  (if has("tagsPolicy") and (.tagsPolicy | IN("frontmatter-only","mixed") | not) then "tagsPolicy must be frontmatter-only or mixed" else empty end),
  (if has("tagStyle") and (.tagStyle | IN("kebab","mixed") | not) then "tagStyle must be kebab or mixed" else empty end),
  (if has("filenameStyle") and (.filenameStyle | IN("kebab","spaces","mixed") | not) then "filenameStyle must be kebab, spaces or mixed" else empty end),
  (if has("archiveMirrorsRoot") and (.archiveMirrorsRoot | type) != "boolean" then "archiveMirrorsRoot must be a boolean" else empty end),
  (["generated","version","folders","frontmatter","types","tagPrefixes","links","capabilities"][] as $k
   | if has($k) | not then "missing key \($k)" else empty end),
  (keys[] | select(IN("generated","version","folders","frontmatter","types","typeAliases","tagPrefixes","links","language","capabilities","otherFolders","perType","prefixVocab","structure","maxDepth","hubs","journal","typeField","createdField","tagsPolicy","tagStyle","filenameStyle","archiveMirrorsRoot") | not) | "unknown key \(.)")
] | .[]' "$F") || { echo "not valid JSON or unexpected shape: $F"; exit 1; }

if [ -n "$PROBLEMS" ]; then
    printf '%s\n' "$PROBLEMS"
    exit 1
fi
echo ok
