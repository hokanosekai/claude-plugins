---
name: writing-voice
description: >-
  This skill should be used before drafting prose meant for someone else: "write a README",
  "cover letter", "write an email", "public message", "post", "documentation", "spec",
  "draft a message". Loads the user's voice profile (tone, structure, red lines) and applies it.
---

# writing-voice

Apply the user's voice profile to any text meant for someone else.

## Steps

1. Read the profile: `${user_config.voice_profile}` (source of truth, do not copy it elsewhere). Option empty: go to the fallback.
2. Pick the register from the profile:
   - measured, structured, thoughtful: README, application, email, public message, doc, spec
   - raw: quick notes and chat for oneself
3. Apply the profile's voice, structure, form of address, convictions and red lines. A global writing rule the user loaded (for example a ban on em-dashes) wins over the profile, in every language.
4. English text: if `${user_config.voice_rules_en}` is set, read it too (it wins over the profile on conflict).
5. Before delivering, run the checklist: consistent tone, directness, dense and action-oriented structure, no banned phrase, uneven text rather than smoothed out.

## Fallback

Profile missing (empty `voice_profile` option) or unreadable: say so clearly, write in a neutral, plain style, and ask for access to be restored before any sensitive writing.
