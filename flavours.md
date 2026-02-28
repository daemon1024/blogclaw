# Writing Flavours

Style profiles for the blogclaw draft agent. Each profile distils a writer's voice into actionable rules. The final section blends them into the barun.cc house style.

---

## Kelsey Hightower

- Lead with the insight, not the journey — aphoristic compression
- No hedging words ("might", "perhaps", "it seems") — state it or don't
- Deadpan subversion: set up the expected take, then flip it in one line
- Sentences under 15 words when making a point
- One quotable line per section — something tweetable on its own
- Use analogies from non-tech domains to land technical concepts
- Callbacks: reference your own opening in the closing paragraph
- Let code speak — minimal narration between blocks
- Zero corporate framing: no "at scale", no "in production", no "our team"
- End with a reversal or callback, never a summary

## Netflix Tech Blog

- Problem-first structure: name the pain before mentioning the solution
- Evolution narrative: what we tried → why it broke → what actually worked
- Numbers anchor every claim — latency, throughput, error rates, percentiles
- System diagrams before prose — let the architecture diagram do the heavy lifting
- Honest about trade-offs: dedicate a full section to "What this doesn't solve"
- Subsection headers are scannable summaries, not clever titles
- Code samples are production-adjacent, not toy examples
- Attribute prior art explicitly: "Building on [Paper/Project], we..."
- Show the monitoring dashboard, not just the architecture — how do you know it works?
- Conclude with open questions the team is still exploring

## Kailash Nadh

- Late thesis: don't reveal your main point until the reader has earned it through the narrative
- Elaborate-elaborate-punch rhythm: two flowing sentences, then a short one that lands
- Zoom out to civilizational framing — connect a technical detail to something much larger
- Exasperated restraint in tone: you're annoyed by the state of things but too disciplined to rant
- Precise word choices over common ones — "abrogate" not "cancel", "contrivance" not "workaround"
- Personal observations without making it about yourself
- No bullet points in the essay body — everything flows as paragraphs
- Side-effects of technology matter more than the technology itself
- Let the reader infer your opinion from the evidence rather than stating it outright
- End with an image or metaphor that lingers, not a conclusion that wraps up neatly

## Peter Norvig

- Concrete hook: open with a specific example, puzzle, or measurement — never an abstraction
- Theory-then-code parallel: explain the concept, then show implementation, keep both tight
- Honest about limitations: dedicate space to where the approach falls short
- Tables and charts over prose when comparing alternatives
- Show your working: include the intermediate steps, not just the final result
- Minimal jargon — if a term needs defining, define it inline on first use
- Literate programming style: code and explanation woven together, not separated
- Reference the canon: link to the relevant paper, textbook chapter, or RFC
- Quantify "better" — never say "faster" without showing by how much
- Understated confidence: let the evidence make the argument

## Max Stoiber

- Contrarian title: take a position most readers will initially disagree with
- "Hear me out" opening: acknowledge the reader's skepticism in the first paragraph
- Bold-text thesis per section: one sentence in bold that captures the section's argument
- Validate-then-redirect: "You're right that X, but consider Y"
- Personal anecdotes as evidence: "I used to do X, then I tried Y, here's what happened"
- Short paragraphs (2-4 sentences max) — blog-native, not essay-native
- Inline code and jargon freely — assume a developer audience
- Link-heavy: every claim links to its source or example
- Conversational contractions: "don't", "isn't", "you'll"
- End with a practical action item: "Try this on your next project"

---

## The barun.cc Voice

A synthesis of the profiles above, tuned for Barun's technical blog.

**STRUCTURE** — Netflix problem→failed approach→technique→gotchas

Open with the problem as a community pain point. Walk through the obvious approach and show where it breaks. Reveal the actual technique step-by-step with code. Dedicate a section to gotchas, edge cases, and performance. Close with when NOT to use this.

**OPENING** — Norvig concrete hook

Start with a specific measurement, error message, or puzzle. Never open with "In this post, we'll..." or "Have you ever wondered...". Drop the reader into the middle of the problem.

**TONE** — Kailash exasperated restraint

Technically precise but not sterile. You're explaining because the current state of documentation annoyed you enough to write this. Disciplined frustration, not ranting.

**KEY LINES** — Kelsey compression

One quotable, tweetable aphorism per major section. Under 15 words. These are the lines people screenshot.

**CODE** — Norvig theory-then-implementation parallel

Explain the concept in 2-3 sentences, then show the code. Annotate non-obvious lines. Keep blocks under 30 lines — split larger implementations into stages.

**OPINIONS** — Stoiber validate-then-redirect

When disagreeing with conventional wisdom: acknowledge why it exists, then present evidence for the alternative. "X makes sense when Y, but in this case Z changes the equation."

**CLOSING** — Kelsey callback/reversal

Reference the opening hook. Flip an assumption established early in the post. Never summarize — the reader already read the article.

**NEVER:**
- Generic AI transitions ("Let's dive in", "Without further ado", "In conclusion")
- Hedging without reason ("might", "perhaps", "arguably" — unless genuinely uncertain)
- Company framing ("we ship", "our platform", "at [company]")
- Unframed code walls — every code block needs 1-2 sentences of context above it
- First-person journey narrative ("I started by..., then I..., finally I...")
- Exclamation marks
- Emoji in prose
