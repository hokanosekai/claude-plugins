export const meta = {
  name: 'veille-dig',
  description: 'Parallel deep-dive of selected news items: 1 agent per item researches 3-5 sources, writes a vault knowledge note, marks the item as dug',
  whenToUse: 'After /veille triage: pass the selected IDs to dig them all in parallel. Args { itemIds, vaultPath, topicFolders, today } required, qmdCollection and fallbackFolder optional (defaults "vault" and "knowledge"). The selection stays with the /veille skill (AskUserQuestion).',
  phases: [
    { title: 'Dig', detail: 'research + note writing, 1 agent per item', model: 'sonnet' },
  ],
}

// args: { itemIds: ["id1", ...], vaultPath: "/abs/vault", topicFolders: { "<topicId>": "<folder relative to the vault>" },
//         today: "YYYY-MM-DD", qmdCollection?: "vault", fallbackFolder?: "knowledge" }
const parsedArgs = typeof args === 'string' && args ? JSON.parse(args) : args
const itemIds = (parsedArgs && parsedArgs.itemIds) || []
const vaultPath = ((parsedArgs && parsedArgs.vaultPath) || '').replace(/\/+$/, '')
const topicFolders = (parsedArgs && parsedArgs.topicFolders) || null
const today = (parsedArgs && parsedArgs.today) || ''
const qmdCollection = (parsedArgs && parsedArgs.qmdCollection) || 'vault'
const fallbackFolder = ((parsedArgs && parsedArgs.fallbackFolder) || 'knowledge').replace(/^\/+|\/+$/g, '')

if (!vaultPath || !topicFolders || typeof topicFolders !== 'object' || !Object.keys(topicFolders).length) {
  log('Error: vaultPath and topicFolders ({ topicId: folder }) are required. Nothing dug.')
  return { notes: [] }
}
if (!Array.isArray(itemIds) || !itemIds.length) {
  log('No itemId provided: nothing to dig.')
  return { notes: [] }
}

const NOTE_SCHEMA = {
  type: 'object',
  additionalProperties: false,
  properties: {
    id: { type: 'string' },
    title: { type: 'string' },
    topic: { type: 'string', description: 'topic of the item as returned by get_item' },
    path: { type: 'string', description: 'vault-relative path of the written note (or of the existing note in case of a duplicate)' },
    sources: { type: 'integer', description: 'number of sources consulted' },
    summary: { type: 'string', description: 'one line: what was dug' },
    folderFallback: { type: 'boolean', description: 'true if the topic is missing from topicFolders and the fallback folder was used' },
  },
  required: ['id', 'title', 'topic', 'path', 'sources', 'summary', 'folderFallback'],
}

const FOLDER_MAP = JSON.stringify(topicFolders)
const DUP_PREFIX = '[already in vault] '

phase('Dig')
const notes = (await parallel(itemIds.map(id => () =>
  agent(`You dig the news item ${id} and write a knowledge note in the vault.

STEPS
1. Metadata: the veille-vault MCP tool get_item is deferred: ToolSearch query "+veille-vault get_item link_notes" (real names are prefixed by the plugin, do not use select:), then get_item({ id: "${id}" }). Keep its topic field.
2. Research 3-5 sources. WebSearch is deferred (ToolSearch query "select:WebSearch"). To read a web page cleanly, use the defuddle CLI through Bash (\`defuddle <url>\`) if it exists, else WebFetch, rather than raw HTML. Adapt to the nature of the item:
   - CVE/malware/breach: CVSS, affected versions, public PoC, vendor advisory, CISA KEV status
   - AI/LLM: capabilities, limits, usage context
   - tech/devops/kernel/release: changelog, technical details, concrete applicability
   - other: facts, context, primary sources
3. BEFORE writing, check for duplicates. The qmd query MCP tool is deferred (ToolSearch query "+qmd query"). Query the qmd collection "${qmdCollection}" about the item's subject. If a note ALREADY covers this subject (strong match), do NOT write a duplicate: return path = the existing note's path, summary prefixed "${DUP_PREFIX}", and go straight to step 5 (link the existing note). Otherwise continue. If qmd is unavailable, search with Grep in ${vaultPath} on 2-3 distinctive keywords.
4. Write the note. Folder = topicFolders[topic], with topicFolders = ${FOLDER_MAP}.
   Path: ${vaultPath}/<folder>/<slug>.md  (slug = short, descriptive kebab-case).
   If the item's topic is NOT a key of topicFolders: write to ${vaultPath}/${fallbackFolder}/<topic>/<slug>.md and set folderFallback = true.
   FRONTMATTER: follow the vault's frontmatter rules (required fields, closed types, tag prefixes). Read the vault rules if they are loaded (rules vault-frontmatter / vault-tags) or a neighbouring knowledge note in the same folder to copy the shape. Base values: title, created: "${today}", updated: "${today}", the vault's knowledge note type, one-line description, tags (YAML list, lowercase kebab-case, at least 2-3 specific tags, never a wikilink in tags), sources: list of URLs actually consulted.
   links: [] = relative markdown paths to related vault notes when relevant (for example "../concepts/x.md"), NO wikilinks [[...]].
   CONTENT: readable cold 6 months later. Dense structure (headings, lists, code blocks). Hallucinate NOTHING: only sourced facts. If a piece of info (CVSS, version) cannot be found, say so explicitly.
5. Mark the item as handled AND record the link to the note: link_notes({ items: [{ id: "${id}", note_path: "<vault-relative path>" }] }) with the path from step 4 (or the existing note's path in case of a duplicate). This call sets the status to dug and dates the dig. If link_notes is not available, fall back to mark_items with status "dug".

RETURN: id, title, topic, path (relative to the vault), sources (count), summary (1 line), folderFallback.`,
    { label: `dig:${id}`, schema: NOTE_SCHEMA, model: 'sonnet' })
))).filter(Boolean)

const fallbacks = notes.filter(n => n.folderFallback)
if (fallbacks.length) {
  log(`Warning: ${fallbacks.length} note(s) written to the fallback folder ${fallbackFolder}/<topic>/ because the topic is missing from topicFolders: ${fallbacks.map(n => n.topic).join(', ')}.`)
}

return { notes, summary: { dug: notes.length, alreadyInVault: notes.filter(n => n.summary.startsWith(DUP_PREFIX)).length, folderFallback: fallbacks.length } }
