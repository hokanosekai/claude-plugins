export const meta = {
  name: 'veille-score-file',
  description: 'Score a news pool read from a JSON file: each agent reads the file and handles its slice. Variant of veille-score for big pools (multi-day catch-up) where passing the pool in args is unrealistic.',
  whenToUse: 'Multi-day catch-up: args { poolPath, count, profilePath } (required, absolute paths), qmdCollection optional (default "vault"). The file must be a JSON array of items { id, t, k }.',
  phases: [{ title: 'Score', detail: 'one agent per slice of 15 items', model: 'haiku' }],
}

const parsedArgs = typeof args === 'string' && args ? JSON.parse(args) : args
const poolPath = (parsedArgs && parsedArgs.poolPath) || ''
const count = Number((parsedArgs && parsedArgs.count) || 0)
const profilePath = (parsedArgs && parsedArgs.profilePath) || ''
const qmdCollection = (parsedArgs && parsedArgs.qmdCollection) || 'vault'

if (!poolPath || !profilePath || !count) {
  log('Error: poolPath, profilePath (absolute paths) and count are required. Nothing scored.')
  return { scored: [] }
}

// The French enum values (haute/moyenne/basse) and the field name "pourquoi" are the contract of the
// veille-vault MCP server (second_opinion, mark_items, get_briefing). Do not translate them.
const SCORE_SCHEMA = {
  type: 'object',
  additionalProperties: false,
  properties: {
    scored: {
      type: 'array',
      items: {
        type: 'object',
        additionalProperties: false,
        properties: {
          id: { type: 'string' },
          pertinence: { type: 'string', enum: ['haute', 'moyenne', 'basse'] },
          pourquoi: { type: 'string', description: 'one line' },
          matchVault: { type: 'string', description: 'related vault note if qmd matched, else empty' },
        },
        required: ['id', 'pertinence', 'pourquoi', 'matchVault'],
      },
    },
  },
  required: ['scored'],
}

const BATCH = 15
const ranges = []
for (let from = 0; from < count; from += BATCH) {
  ranges.push([from, Math.min(from + BATCH, count) - 1])
}

phase('Score')
const results = (await parallel(ranges.map(([from, to], i) => () =>
  agent(`Score the relevance of news items for the user.

1. Read the user's relevance profile: Read ${profilePath}.
2. Read the pool: Read ${poolPath}. It is a JSON array of items { id, t (title), k (topic) }. Handle ONLY the items at index ${from} to ${to} inclusive (0-based), that is ${to - from + 1} items. Ignore the others.
3. For each item, judge relevance: 'haute' (high) / 'moyenne' (medium) / 'basse' (low).
   - Profile = intent signal (technical terrain, target, explicit interests and noise).
   - Vault = adaptive signal: the qmd query MCP tool is deferred (ToolSearch query "+qmd query"). Query the collection "${qmdCollection}" about the item's subject; a strong match with the corpus pushes toward 'haute' and fills matchVault (note path). No match: matchVault = "". If qmd is unavailable, skip this signal.
   - 'haute' = what the profile's high-relevance section describes (the one about what deserves a knowledge note): to dig into a note.
   - 'moyenne' = what the profile lists as also relevant, non-core: to present, not to dig by default.
   - 'basse' = what the profile's noise section describes.
4. pourquoi = one line justifying the tier, in the language of the profile.
5. Invent NOTHING: judge only the items in the file, and return their id EXACTLY as it appears in the file.

Answer with { scored: [...] } and only your ${to - from + 1} items.`,
    { label: `score:${from}-${to}`, schema: SCORE_SCHEMA, model: 'haiku' })
))).filter(Boolean).flatMap(r => r.scored)

return { scored: results }
