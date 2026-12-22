# shellcheck shell=bash
# Forgejo client for agents. Every request goes over HTTPS to $FORGEJO_URL/api/v1.
# Agents may run the read commands (GET only) without a prompt. Each write command
# needs a matching `ask` rule in claude/settings.json, and takes its content as
# arguments (never stdin or a file) so the prompt shows what will be sent.

base="${FORGEJO_URL:-https://forgejo.davegallant.ca}"

usage() {
  cat <<'EOF'
Usage: fj <command> [args]

Read:
  runs OWNER/REPO [LIMIT]       recent workflow runs (default 10)
  jobs OWNER/REPO RUN_ID        jobs of a run (RUN_ID is the `id` column of `runs`)
  log  OWNER/REPO JOB_ID [Q]    plaintext log of a job, optionally only lines containing Q
  prs  OWNER/REPO [STATE]       pull requests (open, closed or all; default open)
  pr   OWNER/REPO NUMBER [diff] one pull request with its CI status, or its diff
  issues OWNER/REPO [STATE]     issues (open, closed or all; default open)
  releases OWNER/REPO [LIMIT]   recent releases (default 10)
  api  PATH                     raw GET of /api/v1/PATH (PATH must start with repos/)

Write:
  dispatch OWNER/REPO WORKFLOW REF [KEY=VALUE...]   start a workflow (WORKFLOW is a file name)
  pr-create OWNER/REPO HEAD BASE TITLE [BODY]       open a pull request
  comment OWNER/REPO NUMBER BODY                    comment on an issue or pull request

Reads need FORGEJO_TOKEN (scopes read:repository, read:issue). Writes need
FORGEJO_WRITE_TOKEN (scopes write:repository, write:issue).
FORGEJO_URL overrides the host.
EOF
}

die() {
  echo "fj: $*" >&2
  exit 1
}

checkRepo() {
  [[ $1 =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ && $1 != *..* ]] || die "expected OWNER/REPO, got '$1'"
}

checkId() {
  [[ $1 =~ ^[0-9]+$ ]] || die "expected a numeric id, got '$1'"
}

checkState() {
  [[ $1 =~ ^(open|closed|all)$ ]] || die "expected open, closed or all, got '$1'"
}

# request TOKEN PATH [CURL_ARGS...]
# The token goes in through a header file so it never appears in argv.
# On an HTTP error the response body (Forgejo's message) goes to stderr.
request() {
  local body
  body=$(curl --fail-with-body --silent --show-error --proto '=https' \
    --header @<(printf 'Authorization: token %s\n' "$1") \
    "$base/api/v1/$2" "${@:3}") || {
    [ -n "$body" ] && echo "$body" >&2
    exit 1
  }
  printf '%s\n' "$body"
}

get() {
  [ -n "${FORGEJO_TOKEN:-}" ] || die "FORGEJO_TOKEN is not set"
  request "$FORGEJO_TOKEN" "$1" --get "${@:2}"
}

# post PATH JSON
post() {
  [ -n "${FORGEJO_WRITE_TOKEN:-}" ] || die "FORGEJO_WRITE_TOKEN is not set"
  request "$FORGEJO_WRITE_TOKEN" "$1" --json "$2"
}

cmd="${1:-}"
[ $# -gt 0 ] && shift

case "$cmd" in
runs)
  [ $# -ge 1 ] || die "usage: fj runs OWNER/REPO [LIMIT]"
  checkRepo "$1"
  limit="${2:-10}"
  checkId "$limit"
  get "repos/$1/actions/runs" --data-urlencode "limit=$limit" |
    jq -r '["id", "#", "status", "event", "ref", "created", "title"],
      (.workflow_runs[] | [.id, .index_in_repo, .status, .event, .prettyref, .created, .title])
      | @tsv'
  ;;
jobs)
  [ $# -eq 2 ] || die "usage: fj jobs OWNER/REPO RUN_ID"
  checkRepo "$1"
  checkId "$2"
  get "repos/$1/actions/runs/$2/jobs" |
    jq -r '["id", "status", "attempt", "name"],
      (.[] | [.id, .status, .attempt, .name])
      | @tsv'
  ;;
log)
  [ $# -ge 2 ] || die "usage: fj log OWNER/REPO JOB_ID [Q]"
  checkRepo "$1"
  checkId "$2"
  if [ -n "${3:-}" ]; then
    get "repos/$1/actions/jobs/$2/logs" --data-urlencode "q=$3"
  else
    get "repos/$1/actions/jobs/$2/logs"
  fi
  ;;
prs)
  [ $# -ge 1 ] && [ $# -le 2 ] || die "usage: fj prs OWNER/REPO [STATE]"
  checkRepo "$1"
  state="${2:-open}"
  checkState "$state"
  get "repos/$1/pulls" --data-urlencode "state=$state" --data-urlencode "limit=50" |
    jq -r '["#", "state", "author", "head", "base", "updated", "title"],
      (.[] | [.number, (if .merged then "merged" else .state end), .user.login, .head.ref, .base.ref, .updated_at, .title])
      | @tsv'
  ;;
pr)
  [ $# -ge 2 ] && [ $# -le 3 ] || die "usage: fj pr OWNER/REPO NUMBER [diff]"
  checkRepo "$1"
  checkId "$2"
  if [ $# -eq 3 ]; then
    [ "$3" = diff ] || die "expected 'diff', got '$3'"
    get "repos/$1/pulls/$2.diff"
    exit
  fi
  pull=$(get "repos/$1/pulls/$2")
  sha=$(jq -r '.head.sha' <<<"$pull")
  jq -r '"#\(.number) \(.title)",
    "state: \(if .merged then "merged" else .state end), mergeable: \(.mergeable)",
    "author: \(.user.login)",
    "branch: \(.head.ref) -> \(.base.ref) (\(.head.sha))",
    "url: \(.html_url)",
    "", (.body // "")' <<<"$pull"
  echo
  get "repos/$1/commits/$sha/status" |
    jq -r '"ci: \(if .state == "" or .state == null then "none" else .state end)",
      ((.statuses // [])[] | "  \(.status)\t\(.context)\t\(.description)")'
  ;;
issues)
  [ $# -ge 1 ] && [ $# -le 2 ] || die "usage: fj issues OWNER/REPO [STATE]"
  checkRepo "$1"
  state="${2:-open}"
  checkState "$state"
  get "repos/$1/issues" --data-urlencode "type=issues" --data-urlencode "state=$state" --data-urlencode "limit=50" |
    jq -r '["#", "state", "author", "updated", "labels", "title"],
      (.[] | [.number, .state, .user.login, .updated_at, ([(.labels // [])[].name] | join(",")), .title])
      | @tsv'
  ;;
releases)
  [ $# -ge 1 ] && [ $# -le 2 ] || die "usage: fj releases OWNER/REPO [LIMIT]"
  checkRepo "$1"
  limit="${2:-10}"
  checkId "$limit"
  get "repos/$1/releases" --data-urlencode "limit=$limit" |
    jq -r '["tag", "published", "draft", "prerelease", "name"],
      (.[] | [.tag_name, .published_at, .draft, .prerelease, .name])
      | @tsv'
  ;;
dispatch)
  [ $# -ge 3 ] || die "usage: fj dispatch OWNER/REPO WORKFLOW REF [KEY=VALUE...]"
  checkRepo "$1"
  [[ $2 =~ ^[A-Za-z0-9_.-]+\.ya?ml$ ]] || die "expected a workflow file name, got '$2'"
  for input in "${@:4}"; do
    [[ $input == ?*=* ]] || die "expected KEY=VALUE, got '$input'"
  done
  payload=$(jq -n --arg ref "$3" '{
    ref: $ref,
    return_run_info: true,
    inputs: ($ARGS.positional | map(index("=") as $i | {key: .[:$i], value: .[$i + 1:]}) | from_entries)
  }' --args -- "${@:4}")
  post "repos/$1/actions/workflows/$2/dispatches" "$payload" |
    jq -r '"started run \(.id) (#\(.run_number))"'
  ;;
pr-create)
  [ $# -ge 4 ] && [ $# -le 5 ] || die "usage: fj pr-create OWNER/REPO HEAD BASE TITLE [BODY]"
  checkRepo "$1"
  payload=$(jq -n --arg head "$2" --arg base "$3" --arg title "$4" --arg body "${5:-}" \
    '{head: $head, base: $base, title: $title, body: $body}')
  post "repos/$1/pulls" "$payload" | jq -r '.html_url'
  ;;
comment)
  [ $# -eq 3 ] || die "usage: fj comment OWNER/REPO NUMBER BODY"
  checkRepo "$1"
  checkId "$2"
  [ -n "$3" ] || die "comment body is empty"
  payload=$(jq -n --arg body "$3" '{body: $body}')
  post "repos/$1/issues/$2/comments" "$payload" | jq -r '.html_url'
  ;;
api)
  [ $# -eq 1 ] || die "usage: fj api PATH"
  [[ $1 =~ ^repos/[^:]*$ && $1 != *..* ]] || die "PATH must start with repos/ and contain no '..'"
  get "$1"
  ;;
-h | --help | help | "")
  usage
  ;;
*)
  usage >&2
  exit 1
  ;;
esac
