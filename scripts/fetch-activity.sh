#!/usr/bin/env bash
#
# fetch-activity.sh — Fetch GitHub activity for a user over a date range.
# Outputs a single JSON document to stdout. Progress/errors go to stderr.
#
set -euo pipefail

# ── Defaults ──────────────────────────────────────────────────────────────────
USER=""
SINCE=""
UNTIL=""
DEEP=false
API_CALLS=0

# ── Argument Parsing ─────────────────────────────────────────────────────────
while [[ $# -gt 0 ]]; do
  case "$1" in
    --user)   USER="$2";  shift 2 ;;
    --since)  SINCE="$2"; shift 2 ;;
    --until)  UNTIL="$2"; shift 2 ;;
    --deep)   DEEP=true;  shift   ;;
    *) echo "Unknown arg: $1" >&2; exit 1 ;;
  esac
done

# ── Preflight Checks ────────────────────────────────────────────────────────
for bin in gh jq; do
  if ! command -v "$bin" &>/dev/null; then
    echo "ERROR: '$bin' is required but not found in PATH." >&2
    exit 1
  fi
done

if ! gh auth status &>/dev/null; then
  echo "ERROR: gh is not authenticated. Run 'gh auth login' first." >&2
  exit 1
fi

if [[ -z "$USER" ]]; then
  USER="$(gh api user --jq '.login')"
  ((API_CALLS++))
  echo "Auto-detected user: $USER" >&2
fi

# Date defaults: yesterday → today
if [[ -z "$SINCE" ]]; then
  if [[ "$(uname)" == "Darwin" ]]; then
    SINCE="$(date -v-1d '+%Y-%m-%d')"
  else
    SINCE="$(date -d 'yesterday' '+%Y-%m-%d')"
  fi
fi
if [[ -z "$UNTIL" ]]; then
  UNTIL="$(date '+%Y-%m-%d')"
fi

echo "Fetching activity for $USER from $SINCE to $UNTIL (deep=$DEEP)" >&2

# ── Helper: safe gh api call with error handling ─────────────────────────────
gh_api() {
  local endpoint="$1"; shift
  ((API_CALLS++))
  local result
  if result="$(gh api "$endpoint" "$@" 2>/dev/null)"; then
    echo "$result"
  else
    echo "WARN: API call failed: $endpoint" >&2
    echo "null"
  fi
}

# ── Helper: check rate limit ────────────────────────────────────────────────
check_rate_limit() {
  local remaining
  remaining="$(gh api rate_limit --jq '.rate.remaining' 2>/dev/null || echo "unknown")"
  ((API_CALLS++))
  if [[ "$remaining" != "unknown" ]] && [[ "$remaining" -lt 50 ]]; then
    local reset
    reset="$(gh api rate_limit --jq '.rate.reset' 2>/dev/null || echo "unknown")"
    echo "WARN: Rate limit low ($remaining remaining). Resets at epoch $reset." >&2
    if [[ "$remaining" -lt 10 ]]; then
      echo "ERROR: Rate limit nearly exhausted. Saving partial results." >&2
      return 1
    fi
  fi
  return 0
}

# ── Helper: check if a repo is public ────────────────────────────────────────
declare -A REPO_VISIBILITY_CACHE
is_public_repo() {
  local repo="$1"
  if [[ -n "${REPO_VISIBILITY_CACHE[$repo]+x}" ]]; then
    echo "${REPO_VISIBILITY_CACHE[$repo]}"
    return
  fi
  local vis
  vis="$(gh api "repos/$repo" --jq '.private' 2>/dev/null || echo "true")"
  ((API_CALLS++))
  if [[ "$vis" == "false" ]]; then
    REPO_VISIBILITY_CACHE[$repo]="true"
    echo "true"
  else
    REPO_VISIBILITY_CACHE[$repo]="false"
    echo "false"
  fi
}

# ── Phase 1: Fetch Events (up to 3 pages) ───────────────────────────────────
echo "Fetching events..." >&2
ALL_EVENTS="[]"

for page in 1 2 3; do
  echo "  Events page $page..." >&2
  PAGE_EVENTS="$(gh_api "/users/$USER/events?per_page=100&page=$page")"

  if [[ "$PAGE_EVENTS" == "null" ]] || [[ "$(echo "$PAGE_EVENTS" | jq 'length')" -eq 0 ]]; then
    break
  fi

  # Filter events within date range
  FILTERED="$(echo "$PAGE_EVENTS" | jq --arg since "$SINCE" --arg until "$UNTIL" '
    [.[] | select(
      (.created_at[:10] >= $since) and (.created_at[:10] <= $until)
    )]
  ')"

  ALL_EVENTS="$(jq -s '.[0] + .[1]' <(echo "$ALL_EVENTS") <(echo "$FILTERED"))"

  # If earliest event on this page is before our range, stop
  EARLIEST="$(echo "$PAGE_EVENTS" | jq -r 'last | .created_at[:10]')"
  if [[ "$EARLIEST" < "$SINCE" ]]; then
    break
  fi
done

EVENT_COUNT="$(echo "$ALL_EVENTS" | jq 'length')"
echo "Found $EVENT_COUNT events in range." >&2

# ── Tally events by type ────────────────────────────────────────────────────
EVENTS_BY_TYPE="$(echo "$ALL_EVENTS" | jq '
  group_by(.type) | map({(.[0].type): length}) | add // {}
')"

REPOS_TOUCHED="$(echo "$ALL_EVENTS" | jq '[.[].repo.name] | unique')"

# ── Phase 2: Process PullRequestEvents ───────────────────────────────────────
echo "Processing pull request events..." >&2
PR_EVENTS="$(echo "$ALL_EVENTS" | jq '[.[] | select(.type == "PullRequestEvent")]')"
PR_REVIEW_EVENTS="$(echo "$ALL_EVENTS" | jq '[.[] | select(.type == "PullRequestReviewEvent")]')"

# Collect unique PRs to drill down
PR_KEYS="$(echo "$PR_EVENTS" | jq -r '[.[] | "\(.repo.name)|\(.payload.pull_request.number)"] | unique | .[]')"
PR_REVIEW_KEYS="$(echo "$PR_REVIEW_EVENTS" | jq -r '[.[] | "\(.repo.name)|\(.payload.pull_request.number)"] | unique | .[]')"

# Merge and deduplicate
ALL_PR_KEYS="$(echo -e "${PR_KEYS}\n${PR_REVIEW_KEYS}" | sort -u | grep -v '^$' || true)"

PULL_REQUESTS="[]"
REVIEWS_GIVEN="[]"

while IFS='|' read -r repo pr_num; do
  [[ -z "$repo" ]] && continue

  if ! check_rate_limit; then break; fi

  echo "  Drilling into PR $repo#$pr_num..." >&2
  is_pub="$(is_public_repo "$repo")"

  # PR detail
  PR_DETAIL="$(gh_api "repos/$repo/pulls/$pr_num")"
  if [[ "$PR_DETAIL" == "null" ]]; then
    echo "    WARN: Could not fetch PR detail, skipping." >&2
    continue
  fi

  PR_TITLE="$(echo "$PR_DETAIL" | jq -r '.title // ""')"
  PR_BODY="$(echo "$PR_DETAIL" | jq -r '.body // ""')"
  PR_STATE="$(echo "$PR_DETAIL" | jq -r '.state // ""')"

  # PR files
  PR_FILES="$(gh_api "repos/$repo/pulls/$pr_num/files")"
  if [[ "$DEEP" == "false" ]] && [[ "$PR_FILES" != "null" ]]; then
    PR_FILES="$(echo "$PR_FILES" | jq '
      [.[] | {
        filename, status, additions, deletions, changes,
        patch: (if .patch then (.patch | split("\n") | .[0:20] | join("\n")) else null end)
      }]
    ')"
  elif [[ "$PR_FILES" != "null" ]]; then
    PR_FILES="$(echo "$PR_FILES" | jq '
      [.[] | { filename, status, additions, deletions, changes, patch }]
    ')"
  fi

  # Issue comments (conversation)
  ISSUE_COMMENTS="$(gh_api "repos/$repo/issues/$pr_num/comments" --jq '
    [.[] | { user: .user.login, body: .body, created_at: .created_at }]
  ')"

  # Review comments (inline on diffs)
  REVIEW_COMMENTS="$(gh_api "repos/$repo/pulls/$pr_num/comments" --jq '
    [.[] | { user: .user.login, body: .body, path: .path, created_at: .created_at }]
  ')"

  # Reviews
  REVIEWS="$(gh_api "repos/$repo/pulls/$pr_num/reviews" --jq "
    [.[] | { user: .user.login, state: .state, body: .body }]
  ")"

  # Build PR object
  PR_OBJ="$(jq -n \
    --arg repo "$repo" \
    --argjson number "$pr_num" \
    --arg title "$PR_TITLE" \
    --arg body "$PR_BODY" \
    --arg state "$PR_STATE" \
    --argjson is_public "$is_pub" \
    --argjson files "${PR_FILES:-null}" \
    --argjson comments "${ISSUE_COMMENTS:-null}" \
    --argjson review_comments "${REVIEW_COMMENTS:-null}" \
    --argjson reviews "${REVIEWS:-null}" \
    '{
      repo: $repo, number: $number, title: $title, body: $body,
      state: $state, is_public: $is_public,
      files: ($files // []), comments: ($comments // []),
      review_comments: ($review_comments // []), reviews: ($reviews // [])
    }'
  )"

  PULL_REQUESTS="$(echo "$PULL_REQUESTS" | jq --argjson pr "$PR_OBJ" '. + [$pr]')"

  # Collect reviews given by this user
  MY_REVIEWS="$(echo "${REVIEWS:-[]}" | jq --arg user "$USER" '
    [.[] | select(.user == $user and .state != "PENDING")]
  ')"
  if [[ "$(echo "$MY_REVIEWS" | jq 'length')" -gt 0 ]]; then
    REVIEW_OBJ="$(jq -n \
      --arg repo "$repo" \
      --argjson pr_number "$pr_num" \
      --argjson is_public "$is_pub" \
      --argjson reviews "$MY_REVIEWS" \
      '[$reviews[] | {
        repo: $repo, pr_number: $pr_number,
        review_state: .state, review_body: .body, is_public: $is_public
      }]'
    )"
    REVIEWS_GIVEN="$(jq -s '.[0] + .[1]' <(echo "$REVIEWS_GIVEN") <(echo "$REVIEW_OBJ"))"
  fi

done <<< "$ALL_PR_KEYS"

# ── Phase 3: Process PushEvents ──────────────────────────────────────────────
echo "Processing push events..." >&2
PUSH_EVENTS="$(echo "$ALL_EVENTS" | jq '[.[] | select(.type == "PushEvent")]')"
PUSHES="[]"

PUSH_DATA="$(echo "$PUSH_EVENTS" | jq -r '.[] | "\(.repo.name)|\(.payload.before)|\(.payload.head)|\(.payload.ref)"')"

while IFS='|' read -r repo before head ref; do
  [[ -z "$repo" ]] && continue

  if ! check_rate_limit; then break; fi

  echo "  Fetching push compare $repo ($before → $head)..." >&2
  is_pub="$(is_public_repo "$repo")"

  COMPARE="$(gh_api "repos/$repo/compare/${before}...${head}")"

  if [[ "$COMPARE" != "null" ]]; then
    COMMITS="$(echo "$COMPARE" | jq '[.commits[] | { sha: .sha[:8], message: .commit.message }]')"
    if [[ "$DEEP" == "false" ]]; then
      FILES_CHANGED="$(echo "$COMPARE" | jq '
        [.files[] | {
          filename, status, additions, deletions, changes,
          patch: (if .patch then (.patch | split("\n") | .[0:20] | join("\n")) else null end)
        }]
      ')"
    else
      FILES_CHANGED="$(echo "$COMPARE" | jq '
        [.files[] | { filename, status, additions, deletions, changes, patch }]
      ')"
    fi
  else
    COMMITS="[]"
    FILES_CHANGED="[]"
  fi

  PUSH_OBJ="$(jq -n \
    --arg repo "$repo" \
    --arg ref "$ref" \
    --argjson is_public "$is_pub" \
    --argjson commits "$COMMITS" \
    --argjson files_changed "$FILES_CHANGED" \
    '{ repo: $repo, ref: $ref, is_public: $is_public, commits: $commits, files_changed: $files_changed }'
  )"

  PUSHES="$(echo "$PUSHES" | jq --argjson push "$PUSH_OBJ" '. + [$push]')"

done <<< "$PUSH_DATA"

# ── Phase 4: Process IssueCommentEvents ──────────────────────────────────────
echo "Processing issue comment events..." >&2
COMMENT_EVENTS="$(echo "$ALL_EVENTS" | jq '[.[] | select(.type == "IssueCommentEvent")]')"

ISSUES="$(echo "$COMMENT_EVENTS" | jq --arg user "$USER" '
  [.[] | {
    repo: .repo.name,
    number: .payload.issue.number,
    title: .payload.issue.title,
    action: .payload.action,
    comment_body: .payload.comment.body,
    is_public: true
  }]
')"
# Note: is_public defaults true here; events API mostly surfaces public activity.
# The agent instructions handle privacy for anything is_public=false.

# ── Phase 5: Search API supplement ───────────────────────────────────────────
echo "Running supplementary search..." >&2
SEARCH_QUERY="involves:$USER type:pr updated:${SINCE}..${UNTIL}"
SEARCH_RESULTS="$(gh_api "search/issues?q=$(printf '%s' "$SEARCH_QUERY" | jq -sRr @uri)&per_page=30")"

if [[ "$SEARCH_RESULTS" != "null" ]]; then
  SEARCH_PRS="$(echo "$SEARCH_RESULTS" | jq -r '
    .items // [] | [.[] | {
      repo: (.repository_url | split("/") | .[-2:] | join("/")),
      number: .number,
      title: .title,
      state: .state
    }]
  ')"

  # Find PRs from search that weren't already in our events
  EXISTING_PR_IDS="$(echo "$PULL_REQUESTS" | jq -r '[.[] | "\(.repo)#\(.number)"] | .[]')"

  while read -r line; do
    [[ -z "$line" ]] && continue
    repo="$(echo "$line" | jq -r '.repo')"
    num="$(echo "$line" | jq -r '.number')"
    key="${repo}#${num}"

    if ! echo "$EXISTING_PR_IDS" | grep -qF "$key"; then
      if ! check_rate_limit; then break; fi

      echo "  Supplementing PR from search: $key..." >&2
      is_pub="$(is_public_repo "$repo")"

      PR_DETAIL="$(gh_api "repos/$repo/pulls/$num")"
      if [[ "$PR_DETAIL" == "null" ]]; then continue; fi

      PR_TITLE="$(echo "$PR_DETAIL" | jq -r '.title // ""')"
      PR_BODY="$(echo "$PR_DETAIL" | jq -r '.body // ""')"
      PR_STATE="$(echo "$PR_DETAIL" | jq -r '.state // ""')"

      PR_FILES="$(gh_api "repos/$repo/pulls/$num/files")"
      if [[ "$DEEP" == "false" ]] && [[ "$PR_FILES" != "null" ]]; then
        PR_FILES="$(echo "$PR_FILES" | jq '
          [.[] | {
            filename, status, additions, deletions, changes,
            patch: (if .patch then (.patch | split("\n") | .[0:20] | join("\n")) else null end)
          }]
        ')"
      elif [[ "$PR_FILES" != "null" ]]; then
        PR_FILES="$(echo "$PR_FILES" | jq '
          [.[] | { filename, status, additions, deletions, changes, patch }]
        ')"
      fi

      PR_OBJ="$(jq -n \
        --arg repo "$repo" \
        --argjson number "$num" \
        --arg title "$PR_TITLE" \
        --arg body "$PR_BODY" \
        --arg state "$PR_STATE" \
        --argjson is_public "$is_pub" \
        --argjson files "${PR_FILES:-null}" \
        '{
          repo: $repo, number: $number, title: $title, body: $body,
          state: $state, is_public: $is_public,
          files: ($files // []), comments: [], review_comments: [], reviews: []
        }'
      )"
      PULL_REQUESTS="$(echo "$PULL_REQUESTS" | jq --argjson pr "$PR_OBJ" '. + [$pr]')"
    fi
  done <<< "$(echo "$SEARCH_PRS" | jq -c '.[]')"
fi

# ── Phase 6: Assemble final JSON ────────────────────────────────────────────
echo "Assembling output ($API_CALLS API calls made)..." >&2

FETCHED_AT="$(date -u '+%Y-%m-%dT%H:%M:%SZ')"

jq -n \
  --arg user "$USER" \
  --arg since "$SINCE" \
  --arg until "$UNTIL" \
  --argjson deep "$DEEP" \
  --arg fetched_at "$FETCHED_AT" \
  --argjson api_calls "$API_CALLS" \
  --argjson total "$EVENT_COUNT" \
  --argjson by_type "$EVENTS_BY_TYPE" \
  --argjson repos_touched "$REPOS_TOUCHED" \
  --arg date_range "${SINCE}..${UNTIL}" \
  --argjson pull_requests "$PULL_REQUESTS" \
  --argjson pushes "$PUSHES" \
  --argjson issues "$ISSUES" \
  --argjson reviews_given "$REVIEWS_GIVEN" \
  '{
    meta: {
      user: $user, since: $since, until: $until,
      deep: $deep, fetched_at: $fetched_at, api_calls_made: $api_calls
    },
    events_summary: {
      total: $total, by_type: $by_type,
      repos_touched: $repos_touched, date_range: $date_range
    },
    pull_requests: $pull_requests,
    pushes: $pushes,
    issues: $issues,
    reviews_given: $reviews_given
  }'

echo "Done." >&2
