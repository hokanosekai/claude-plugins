export const meta = {
  name: 'veille-score',
  description: 'Score the relevance of news items against the user profile and the vault (qmd): tier haute/moyenne/basse plus a one-line reason',
  whenToUse: 'Called by /veille after the fetch, on the pool of today\'s items plus caught-up days. Args { pool, profilePath } required, qmdCollection optional (default "vault").',
  phases: [{ title: 'Score', detail: 'one agent per batch of items', model: 'haiku' }],
}

const parsedArgs = typeof args === 'string' && args ? JSON.parse(args) : args
const pool = (parsedArgs && parsedArgs.pool) || []
const profilePath = (parsedArgs && parsedArgs.profilePath) || ''
const qmdCollection = (parsedArgs && parsedArgs.qmdCollection) || 'vault'

if (!profilePath) {
  log('Error: profilePath is required (absolute path of the relevance profile). Nothing scored.')
  return { scored: [] }
}
if (!pool.length) {
  log('Empty pool: nothing to score.')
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

// Batches keep large pools (e.g. 57 items) within the time limit
const BATCH = 15
const batches = []
for (let i = 0; i < pool.length; i += BATCH) batches.push(pool.slice(i, i + BATCH))

phase('Score')
const results = (await parallel(batches.map((batch, i) => () =>
  agent(`Score the relevance of these news items for the user.

1. Read the user's relevance profile: Read ${profilePath}.
2. For each item, judge relevance: 'haute' (high) / 'moyenne' (medium) / 'basse' (low).
   - Profile = intent signal (technical terrain, target, explicit interests and noise).
   - Vault = adaptive signal: the qmd query MCP tool is deferred (ToolSearch query "+qmd query"). Query the collection "${qmdCollection}" about the item's subject; a strong match with the corpus pushes toward 'haute' and fills matchVault (note path). No match: matchVault = "". If qmd is unavailable, skip this signal.
   - 'haute' = what the profile's high-relevance section describes (the one about what deserves a knowledge note): to dig into a note.
   - 'moyenne' = what the profile lists as also relevant, non-core: to present, not to dig by default.
   - 'basse' = what the profile's noise section describes.
3. pourquoi = one line justifying the tier, in the language of the profile.
4. Invent NOTHING: judge only the items provided, return their id unchanged.

items: ${JSON.stringify(batch)}`,
    { label: `score:batch${i + 1}`, schema: SCORE_SCHEMA, model: 'haiku' })
))).filter(Boolean).flatMap(r => r.scored)

return { scored: results }
