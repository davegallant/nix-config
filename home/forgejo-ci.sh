# shellcheck shell=bash
# Read-only Forgejo Actions client. Every request is an HTTPS GET to
# $FORGEJO_URL/api/v1, which is what lets agents run it without a prompt.

base="${FORGEJO_URL:-https://forgejo.davegallant.ca}"

usage() {
  cat <<'EOF'
Usage: forgejo-ci <command> [args]

  runs OWNER/REPO [LIMIT]       recent workflow runs (default 10)
  jobs OWNER/REPO RUN_ID        jobs of a run (RUN_ID is the `id` column of `runs`)
  log  OWNER/REPO JOB_ID [Q]    plaintext log of a job, optionally only lines containing Q
  api  PATH                     raw GET of /api/v1/PATH (PATH must start with repos/)

Needs FORGEJO_TOKEN (scope read:repository). FORGEJO_URL overrides the host.
EOF
}

die() {
  echo "forgejo-ci: $*" >&2
  exit 1
}

checkRepo() {
  [[ $1 =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]] || die "expected OWNER/REPO, got '$1'"
}

checkId() {
  [[ $1 =~ ^[0-9]+$ ]] || die "expected a numeric id, got '$1'"
}

# The token goes in through a header file so it never appears in argv.
# On an HTTP error the response body (Forgejo's message) goes to stderr.
get() {
  [ -n "${FORGEJO_TOKEN:-}" ] || die "FORGEJO_TOKEN is not set"
  local body
  body=$(curl --fail-with-body --silent --show-error --proto '=https' --get \
    --header @<(printf 'Authorization: token %s\n' "$FORGEJO_TOKEN") \
    "$base/api/v1/$1" "${@:2}") || {
    [ -n "$body" ] && echo "$body" >&2
    exit 1
  }
  printf '%s\n' "$body"
}

cmd="${1:-}"
[ $# -gt 0 ] && shift

case "$cmd" in
runs)
  [ $# -ge 1 ] || die "usage: forgejo-ci runs OWNER/REPO [LIMIT]"
  checkRepo "$1"
  limit="${2:-10}"
  checkId "$limit"
  get "repos/$1/actions/runs" --data-urlencode "limit=$limit" |
    jq -r '["id", "#", "status", "event", "ref", "created", "title"],
      (.workflow_runs[] | [.id, .index_in_repo, .status, .event, .prettyref, .created, .title])
      | @tsv'
  ;;
jobs)
  [ $# -eq 2 ] || die "usage: forgejo-ci jobs OWNER/REPO RUN_ID"
  checkRepo "$1"
  checkId "$2"
  get "repos/$1/actions/runs/$2/jobs" |
    jq -r '["id", "status", "attempt", "name"],
      (.[] | [.id, .status, .attempt, .name])
      | @tsv'
  ;;
log)
  [ $# -ge 2 ] || die "usage: forgejo-ci log OWNER/REPO JOB_ID [Q]"
  checkRepo "$1"
  checkId "$2"
  if [ -n "${3:-}" ]; then
    get "repos/$1/actions/jobs/$2/logs" --data-urlencode "q=$3"
  else
    get "repos/$1/actions/jobs/$2/logs"
  fi
  ;;
api)
  [ $# -eq 1 ] || die "usage: forgejo-ci api PATH"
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
