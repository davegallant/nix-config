#!/usr/bin/env bash
# Start a new agent session inside a repo and hand it a task, so the session
# is filed under that repo (lobby channels key off a session's starting cwd).
set -euo pipefail

usage() {
  cat >&2 <<'EOF'
Usage: agent-hop [--agent claude|codex|opencode] [--tab|--bg] <owner/repo|path> <prompt>

  --agent  agent to start (default: claude)
  --tab    open a tab running the agent (default inside Ghostty, and inside Rex
           on macOS); on Linux, claude starts in the background and the tab
           attaches to it
  --bg     start a background Claude session without a tab (claude only; default
           elsewhere). An untrusted repo still opens a tab, to accept the prompt

<owner/repo> resolves to ~/src/github.com/<owner>/<repo>, cloned if missing.
The prompt may also be piped on stdin when the argument is "-".
EOF
  exit 2
}

agent=claude
mode=""

while [[ $# -gt 0 ]]; do
  case "$1" in
  --agent)
    agent="${2:?$(usage)}"
    shift 2
    ;;
  --tab | --bg)
    mode="${1#--}"
    shift
    ;;
  -h | --help) usage ;;
  --)
    shift
    break
    ;;
  -?*) usage ;;
  *) break ;;
  esac
done

[[ $# -eq 2 ]] || usage
target="$1"
prompt="$2"
[[ "$prompt" == "-" ]] && prompt="$(cat)"
[[ -n "$prompt" ]] || usage

case "$agent" in
claude | codex) prompt_flag="" ;;
# opencode reads a positional argument as the directory to start in.
opencode) prompt_flag="--prompt" ;;
*)
  echo "agent-hop: unknown agent '$agent'" >&2
  exit 2
  ;;
esac

# Resolve the repo directory, cloning owner/repo when it isn't there yet.
if [[ -d "$target" ]]; then
  dir="$(cd "$target" && pwd)"
elif [[ "$target" =~ ^[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+$ ]]; then
  dir="$HOME/src/github.com/$target"
  if [[ ! -d "$dir" ]]; then
    echo "agent-hop: cloning $target → $dir" >&2
    mkdir -p "$(dirname "$dir")"
    gh repo clone "$target" "$dir" >&2
  fi
else
  echo "agent-hop: '$target' is neither a directory nor owner/repo" >&2
  exit 1
fi

os="$(uname -s)"

in_rex() { [[ "$os" == Darwin && "${TERM_PROGRAM:-}" == rex ]]; }

# Print the Rex CLI's path. Rex sets REX_BIN_DIR but often leaves it off PATH.
rex_cli() {
  if [[ -n "${REX_BIN_DIR:-}" && -x "$REX_BIN_DIR/rex" ]]; then
    printf '%s\n' "$REX_BIN_DIR/rex"
  else
    type -P rex
  fi
}

can_tab() {
  case "$os" in
  Darwin)
    if in_rex; then rex_cli >/dev/null; else [[ "${TERM_PROGRAM:-}" == ghostty ]]; fi
    ;;
  Linux)
    # Background Claude sessions lose TERM_PROGRAM but keep the surface id.
    [[ "${TERM_PROGRAM:-}" == ghostty || -n "${GHOSTTY_SURFACE_ID:-}" ]] &&
      command -v ghostty >/dev/null
    ;;
  *) return 1 ;;
  esac
}

if [[ -z "$mode" ]]; then
  if can_tab; then mode="tab"; else mode="bg"; fi
fi

# Run a command in a new tab (Linux). Success only means Ghostty took the request.
ghostty_tab() {
  local args=(+new-tab)
  [[ -z "${GHOSTTY_SURFACE_ID:-}" ]] || args+=("--surface-id=$GHOSTTY_SURFACE_ID")
  args+=("--working-directory=$dir" "--title=$agent: ${dir##*/}")
  ghostty "${args[@]}" -e "$@" >/dev/null
}

# Run a command in a new, focused tab of the caller's Rex session.
rex_tab() {
  "$(rex_cli)" window new "$agent: ${dir##*/}" -c "$dir" -- "$@" >/dev/null
}

open_tab() {
  # Ghostty types `initial input` into the user's shell (fish), so hand it a
  # launcher script path rather than a quoted command line.
  local tmp launcher path_line="" terminal=Ghostty
  ! in_rex || terminal=Rex
  # Linux and Rex tabs run the launcher without the caller's PATH, so pass it along.
  [[ "$os" != Linux && "$terminal" != Rex ]] || path_line="export PATH=$(printf '%q' "$PATH")"
  tmp="$(mktemp -d "${TMPDIR:-/tmp}/agent-hop.XXXXXX")"
  printf '%s' "$prompt" >"$tmp/prompt"
  launcher="$tmp/run"
  cat >"$launcher" <<EOF
#!/usr/bin/env bash
$path_line
cd $(printf '%q' "$dir") || exit 1
prompt="\$(cat $(printf '%q' "$tmp/prompt"))"
rm -rf $(printf '%q' "$tmp")
exec $agent $prompt_flag "\$prompt"
EOF
  chmod +x "$launcher"

  if [[ "$os" == Linux || "$terminal" == Rex ]]; then
    local open=ghostty_tab
    [[ "$terminal" != Rex ]] || open=rex_tab
    if ! "$open" "$launcher"; then
      rm -rf "$tmp"
      echo "agent-hop: could not open a $terminal tab; ask the user to start $agent in $dir" >&2
      return 1
    fi
  else
    osascript - "$dir" "$launcher" <<'EOF' >/dev/null
on run argv
  set {d, c} to argv
  tell application "Ghostty"
    set cfg to {initial working directory:d, initial input:c & linefeed}
    if (count of windows) is 0 then
      new window with configuration cfg
    else
      new tab in front window with configuration cfg
    end if
  end tell
end run
EOF
  fi
  echo "agent-hop: opened a $terminal tab running $agent in $dir"
}

# Start a background Claude session; its output includes the attach command.
start_bg() {
  local out id
  if out="$(cd "$dir" && claude --bg "$prompt" 2>&1)"; then
    printf '%s\n' "$out"
  elif grep -q 'not trusted' <<<"$out" && can_tab; then
    echo "agent-hop: $dir is not trusted yet; opening a tab so the user can accept" >&2
    open_tab
    return
  else
    printf '%s\n' "$out" >&2
    return 1
  fi

  [[ "$mode" == tab ]] || return 0
  # The session is running, so a missing tab is not an error: the attach command
  # printed above still works.
  id="$(sed -E $'s/\x1b\\[[0-9;]*m//g' <<<"$out" | sed -nE '/^ *backgrounded · [[:alnum:]]+/{s/^ *backgrounded · ([[:alnum:]]+).*/\1/p;q;}')"
  if [[ -n "$id" ]] && ghostty_tab "$(command -v claude)" attach "$id"; then
    echo "agent-hop: opened a Ghostty tab attached to $id"
  else
    echo "agent-hop: no tab opened; use the attach command above" >&2
  fi
}

case "$mode" in
tab)
  if ! can_tab; then
    echo "agent-hop: --tab needs Ghostty, or Rex on macOS" >&2
    exit 1
  fi
  if [[ "$os" == Linux && "$agent" == claude ]]; then
    start_bg
  else
    open_tab
  fi
  ;;
bg)
  if [[ "$agent" != claude ]]; then
    echo "agent-hop: --bg supports claude only; ask the user to start $agent in $dir" >&2
    exit 1
  fi
  start_bg
  ;;
esac
