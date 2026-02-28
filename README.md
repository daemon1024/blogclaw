# blogclaw

![blogclaw](https://lh3.googleusercontent.com/gg/AMW1TPqGEMcoWJqIwRMllztMhn2nJf4yekV1TIylAy6vZgQtv4SJZEdeOI30hTvM86ahedzLXTa4cyMBbeK1s5Y--QHo1rjcBpXzuaUb0-3mzY41WROgdfi8Qzkwuz_rXqPSWA1tQlgpw9cgwEnYNiEy-3PdLNlkbEOy3212tweVMB6_MHHAft0=s1024-rj-mp2)

An [OpenClaw](https://openclaw.dev) skill that runs a full blog pipeline — from mining your GitHub activity for generalizable techniques to publishing posts and generating social media copy.

## Pipeline

```
mine → draft → review → promote
```

| Stage | What it does |
|-------|-------------|
| **mine** | Scans GitHub activity, extracts techniques, scores novelty, runs market research, saves pitches to the pipeline |
| **draft** | Takes a pitched idea, writes a full Hugo post with diagrams, opens a PR on your blog repo |
| **review** | Polls open PRs for review comments, pushes fixes automatically, replies to reviewers |
| **promote** | Detects merged PRs, generates social copy (Twitter, LinkedIn, Bluesky), sends to Telegram |

## Architecture

```
SKILL.md                ← Orchestrator: parses commands, dispatches sub-agents
flavours.md             ← Writing style profiles (used by draft agent)
agents/
  mine.md               ← Sub-agent: technique extraction + pitching
  draft.md              ← Sub-agent: write post + generate diagrams + open PR
  review.md             ← Sub-agent: poll PR comments + push fixes
  promote.md            ← Sub-agent: social copy on merge
scripts/
  fetch-activity.sh     ← Bash script: fetches GitHub events via gh API
```

`SKILL.md` is the only registered skill. The `agents/*.md` files are prompt files — the orchestrator reads them and passes them to `sessions_spawn` as sub-agents. They are not standalone skills.

## Usage

```
/blogclaw                          # mine (default, last 24h)
/blogclaw mine --days 7            # mine last 7 days
/blogclaw mine --since 2026-02-01 --until 2026-02-28
/blogclaw mine --deep              # full diffs instead of summaries
/blogclaw draft <idea-id>          # draft a pitched idea into a PR
/blogclaw watch                    # review PR comments + check for merges
/blogclaw status                   # show pipeline overview
```

### Flags

| Flag | Default | Applies to | Description |
|------|---------|------------|-------------|
| `--days N` | `1` | mine | Lookback days |
| `--since YYYY-MM-DD` | yesterday | mine | Start date |
| `--until YYYY-MM-DD` | today | mine | End date |
| `--deep` | off | mine | Full diffs instead of 20-line summaries |
| `--repo owner/repo` | config | draft, watch | Target blog repo |
| `--idea ID` | — | draft | Idea ID to draft |

## Configuration

These constants are hardcoded in `SKILL.md`. Edit them to point at your blog:

| Constant | Value | Description |
|----------|-------|-------------|
| `BLOG_REPO` | `daemon1024/barun.cc` | GitHub repo for the blog |
| `BLOG_URL` | `https://barun.cc` | Published blog base URL |
| `POSTS_PATH` | `content/posts` | Hugo content directory within the repo |
| `DEFAULT_BRANCH` | `master` | Base branch for PRs |

### Committer identity

All GitHub commits are authored by `blogclaw-bot <blogclaw-bot@barun.cc>`. This is set in the Git commits API payload — no separate GitHub account is needed. Authentication uses your existing `GH_TOKEN`.

To change the identity, edit the `author`/`committer` fields in `agents/draft.md` and `agents/review.md`.

## Pipeline State

OpenClaw manages skill memory. All state files live under the skill's `memory/` directory:

| File | Purpose |
|------|---------|
| `memory/blogclaw/pipeline.json` | Tracks every idea through `pitched → pr_open → promoted` |
| `memory/blogclaw/addressed-comments.json` | Records which PR comments have been addressed |
| `memory/blogclaw/{DATE}.md` | Daily mining reports with full pitches and market research |

### Idea lifecycle

```
pitched  →  pr_open  →  promoted
   ↑            |
   └── (closed) ┘   PR closed without merge returns idea to pitched
```

## Writing Style

`flavours.md` contains distilled writing profiles for five writers:

- **Kelsey Hightower** — aphoristic compression, deadpan subversion
- **Netflix Tech Blog** — problem-first structure, evolution narrative
- **Kailash Nadh** — late thesis, exasperated restraint
- **Peter Norvig** — concrete hook, theory-then-code parallel
- **Max Stoiber** — contrarian title, validate-then-redirect

These are blended into **"The barun.cc Voice"** — the house style the draft agent follows. Edit `flavours.md` to match your own voice.

## Requirements

- [OpenClaw](https://openclaw.dev)
- [`gh`](https://cli.github.com/) CLI, authenticated with repo access
- `jq`
- `nano-banana-pro` OpenClaw skill (for diagram generation in draft mode)

## Adapting for Your Blog

If you fork this for your own blog, change these:

1. **`SKILL.md`** — update `BLOG_REPO`, `BLOG_URL`, `POSTS_PATH`, `DEFAULT_BRANCH`
2. **`agents/draft.md`** and **`agents/review.md`** — update the `blogclaw-bot` committer name/email
3. **`agents/mine.md`** — update the `--user` argument in the `fetch-activity.sh` call and the domain signal boosts
4. **`flavours.md`** — replace the writer profiles and voice synthesis with your own
5. **`scripts/fetch-activity.sh`** — no changes needed (user is auto-detected from `gh auth`)

## Privacy

blogclaw enforces strict privacy rules. Private repository details (repo names, PR numbers, feature names, code snippets) are never exposed. All content is abstracted to the technique/pattern level. Public repo contributions can be referenced with full attribution. These rules are embedded in every agent prompt.
