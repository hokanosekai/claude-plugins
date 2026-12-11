#!/usr/bin/env bash
# Fill a rule template from a vault profile (or a proposal) and print it.
# Usage: render.sh <profile-or-proposal.json> <template.md> [vault_path] [--descriptions <json>]
# vault_path defaults to $VAULT_PATH. An optional top-level "ownership" array
# ([{name, description}]) adds folder rows beyond the roles. A line holding only
# a placeholder is dropped when that placeholder renders empty.
# --descriptions takes a JSON file or string: {"folders": {"<folder>": "text"}, "prefixes": {"<prefix>": "text"}}.
# It fills what would otherwise render as "(describe)". Generic defaults for common type and
# prefix names live in templates/preset-profile.json (descriptions).
set -euo pipefail

POS=() DESC='{}'
while [ $# -gt 0 ]; do
    case "$1" in
        --descriptions)
            D="${2:?--descriptions needs a JSON file or string}"
            if [ -f "$D" ]; then DESC=$(jq -c . "$D"); else DESC=$(printf '%s' "$D" | jq -c .); fi
            shift 2 ;;
        *) POS+=("$1"); shift ;;
    esac
done
IN="${POS[0]:-}" TPL="${POS[1]:-}" VP="${POS[2]:-${VAULT_PATH:-<vault_path>}}"
{ [ -f "$IN" ] && [ -f "$TPL" ]; } || { echo "usage: render.sh <profile.json> <template.md> [vault_path] [--descriptions <json>]" >&2; exit 2; }
VP="${VP%/}"
PRESET="$(dirname "${BASH_SOURCE[0]}")/../templates/preset-profile.json"

jq -nr --rawfile tpl "$TPL" --slurpfile in "$IN" --slurpfile preset "$PRESET" --arg vp "$VP" --arg today "$(date +%F)" --argjson desc "$DESC" '
def code: "`\(.)`";
def row2(a; b): "| \(a) | \(b) |";
def row3(a; b; c): "| \(a) | \(b) | \(c) |";
def lines: map(select(. != "")) | join("\n");
def bullet: "- \(.rule) (\(.evidence))";
def fmtof($f; $tf; $formats; $names):
  if $f == $tf then "one of the allowed types" elif $f == "tags" then "YAML list"
  else ($formats[$f] // null) as $x | if $x == null then "string or list" else ($names[$x] // $x) end end;

$in[0] as $i
| ($preset[0].descriptions // {}) as $pd
| ($i.types | if type == "array" then . else .closed end) as $types
| ($i.typeAliases // {}) as $aliases
| ($i.tagPrefixes | if type == "array" then . else .reserved end) as $prefixes
| ($i.frontmatter.required // []) as $req
| ($i.frontmatter.recommended // []) as $rec
| ($i.frontmatter.formats // $preset[0].frontmatter.formats // {}) as $formats
| ($i.typeField // "type") as $typeField
| ($i.createdField // "created") as $createdField
| ($i.folders | if has("roles") then .roles else . end) as $roles
| ($i.ownership // $i.folders.ownership // []) as $own
| ($i.links | if type == "object" then .preferred else . end // "markdown") as $links
| ($i.language // "") as $lang
| ($i.perType // {}) as $perType
| ($i.prefixVocab // {}) as $vocab
| ($i.structure // null) as $structure
| ($i.tagsPolicy // "frontmatter-only") as $tagsPolicy
| ($i.tagStyle // "kebab") as $tagStyle
| ($i.filenameStyle // "kebab") as $fnStyle
| ($i.archiveMirrorsRoot // true) as $mirror
| ($desc.folders // {}) as $dFolders
| ($desc.prefixes // {}) as $dPrefixes

| {inbox: "Uncategorized captures, pending triage", knowledge: "Atomic knowledge notes by domain",
   projects: "Active projects, one subfolder each", journal: "Daily and weekly logs",
   archive: (if $mirror then "Completed or obsolete notes, original path preserved" else "Completed or obsolete notes, flat" end),
   hub: "Maps of content and dashboards", assets: "Images, attachments and other non-note files",
   templates: "Note templates"} as $roleDesc
| ({"YYYY-MM-DD": "`YYYY-MM-DD`", date: "`YYYY-MM-DD`", list: "list", string: "string"}) as $fmtName

| ($roles | to_entries | map(select(.value != null))) as $roleRows
| ($roleRows | map(.value)) as $roleFolders
| ($own | map({key: .name, value: (.description // "")}) | from_entries) as $ownDesc
| (def kindof($k): ($structure // []) | map(select((.kind // "structure") == $k));
   {structure: (kindof("index") + kindof("depth") + kindof("subtree") + kindof("structure")),
    hub: kindof("hub"), journal: kindof("journal"), templates: kindof("templates")}) as $rules
| ($prefixes | map(select($vocab[.] != null and ($vocab[.] | length) > 0)) | .[:2]) as $exPre

| {
    vault_path: $vp,
    # Rule path gates are relative globs; an absolute path never matches. Gate on the vault folder name.
    vault_glob: ("**/" + ($vp | rtrimstr("/") | split("/") | last) + "/**/*.md"),
    generated: ($i.generated // $today),
    type_field: $typeField,
    created_field: $createdField,
    fields_table: (
        ([$req[] | . as $f | row3(code; "required"; fmtof($f; $typeField; $formats; $fmtName))]
         + [$rec[] | . as $f | row3(code; "recommended"; fmtof($f; $typeField; $formats; $fmtName))]) | join("\n")),
    per_type_section: (
        ($types | map(select($perType[.] != null and (($perType[.].required | length) + ($perType[.].recommended | length)) > 0)
            | . as $t | $perType[$t] as $p
            | "### \($t | code)\n\n| Field | Level | Format |\n|-------|-------|--------|\n"
              + ([($p.required[] | [., "required"]), ($p.recommended[] | [., "recommended"])]
                 | map(. as [$f, $lv] | row3($f | code; $lv; ($p.formats[$f] // "string") as $x | $fmtName[$x] // $x)) | join("\n")))
         | join("\n\n")) as $body
        | if $body == "" then "" else "## Fields per type\n\nFields beyond the universal ones, as observed per type.\n\n" + $body end),
    types_table: ($types | map(row2(code; ($pd.types[.] // "(describe)"))) | join("\n")),
    prefixes_table: ($prefixes | map(row3("`\(.)/`"; ($dPrefixes[.] // $pd.prefixes[.] // "(describe)");
        (($vocab[.] // []) | map("`\(.)`") | join(", ")))) | join("\n")),
    prefix_vocab_line: (if ($exPre | length) == 0 then ""
        else "The part after the slash is an open vocabulary: " + ($exPre | map("`\(.)/\($vocab[.][0])`") | join(", ")) + "." end),
    type_aliases_section: (
        if ($aliases | length) == 0 then ""
        else "### Migration table for deprecated types\n\n| Found | Use instead |\n|-------|-------------|\n"
             + ($aliases | to_entries | map(row2(.key | code; .value | code)) | join("\n"))
        end),
    tags_field_line: (if $tagStyle == "kebab" then "- Tags are lowercase kebab-case." else "" end),
    tag_prohibitions: ([
        (if $tagStyle == "kebab" then "- FORBIDDEN: tags with uppercase letters or spaces." else "" end),
        (if $tagsPolicy == "frontmatter-only" then "- FORBIDDEN: inline tags in the body (`#tag`). Frontmatter only." else "" end)] | lines),
    tag_constraints: ([
        (if $tagsPolicy == "frontmatter-only" then "- MUST use frontmatter tags only." else "- Inline `#tags` are tolerated next to frontmatter tags." end),
        (if $tagStyle == "kebab" then "- MUST use lowercase kebab-case." else "" end),
        "- MUST NOT use the `\($typeField)/` prefix. It duplicates the `\($typeField):` field."] | lines),
    free_tag_style: (if $tagStyle == "kebab" then "- MUST be lowercase kebab-case." else "" end),
    tag_anti_style: (if $tagStyle == "kebab" then "- MUST NOT use spaces or uppercase in tags." else "" end),
    dates_line: (if $formats[$createdField] == "date" or $formats[$createdField] == "YYYY-MM-DD" then "- MUST write dates as ISO 8601 (`YYYY-MM-DD`)." else "" end),
    updated_line: (if ($req + $rec) | index("updated") then "- SHOULD update `updated:` on every modification." else "" end),
    filename_line: (if $fnStyle == "kebab" then "- MUST use kebab-case, lowercase, no spaces for filenames."
                    elif $fnStyle == "spaces" then "- Filenames are readable names with spaces and natural case, like the note title."
                    else "" end),
    tags_policy_line: (if $tagsPolicy == "frontmatter-only" then "- MUST use frontmatter tags only, no inline tags." else "- Inline `#tags` are tolerated next to frontmatter tags." end),
    archive_hint: (if $roles.archive == null then "" elif $mirror then " (`\($roles.archive)/<original-path>/`)" else " (`\($roles.archive)/`, flat)" end),
    inbox_constraint: (if $roles.inbox != null then "- New notes MUST go to `\($roles.inbox)/` unless the destination is obvious." else "" end),
    links_policy: (
        if $links == "wikilink"
        then "- MUST use wikilinks `[[note]]` for internal vault references.\n- Markdown links `[text](path.md)` are for external URLs only."
        else "- MUST use markdown links `[text](relative/path.md)` for internal vault references.\n- Wikilinks `[[note]]` may exist in old notes. MUST NOT create new ones." end),
    max_depth: (if $i.maxDepth != null
        then "- MUST NOT exceed \($i.maxDepth) levels of folder depth below a top-level folder (observed: the deepest note sits \($i.maxDepth) levels down)."
        else "- MUST NOT exceed 4 levels of folder depth." end),
    structure_rules: (
        if $structure != null then ($rules.structure | map(bullet) | join("\n"))
        else [ (if $roles.projects != null then "- MUST have an `index.md` in each `\($roles.projects)/<name>/` folder, with a description and links to child notes." else "" end),
               (if $roles.journal != null then "- Daily logs: `\($roles.journal)/daily/YYYY-MM-DD.md`. Weekly logs: `\($roles.journal)/weekly/YYYY-Www.md`." else "" end) ] | lines end),
    hub_section: (
        if $structure != null
        then (if ($rules.hub | length) == 0 then "" else "### Hubs\n\n" + ($rules.hub | map(bullet) | join("\n")) end)
        else (if $roles.hub != null then "### Hubs\n\n- Hubs live in `\($roles.hub)/` and use dataview queries, not manual lists." else "" end) end),
    journal_section: (if ($rules.journal | length) == 0 then "" else "### Journal\n\n" + ($rules.journal | map(bullet) | join("\n")) end),
    templates_section: (if ($rules.templates | length) == 0 then "" else "### Templates\n\n" + ($rules.templates | map(bullet) | join("\n")) end),
    folders_table: (
        ($roleRows | map(. as $r | row2("`\($r.value)/`"; ($dFolders[$r.value] // (if ($ownDesc[$r.value] // "") != "" then $ownDesc[$r.value] else $roleDesc[$r.key] end)))))
        + ($own | map(select(.name as $n | $roleFolders | index($n) | not))
               | map(row2("`\(.name)/`"; ($dFolders[.name] // (if (.description // "") != "" then .description else "(describe)" end)))))
        | join("\n")),
    language_line: (if $lang == "" then "- Notes may be written in any language." else "- Notes are written in `\($lang)`." end)
  } as $ph

| ($tpl | split("\n")
    | map(. as $line
        | ([$line | capture("^\\{\\{(?<k>[a-z_]+)\\}\\}$").k] | first) as $solo
        | if $solo != null and ($ph[$solo] // "x") == "" then empty
          else reduce ($ph | keys[]) as $k ($line; gsub("\\{\\{\($k)\\}\\}"; $ph[$k]))
          end)
    | join("\n"))
' | cat -s
