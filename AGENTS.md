# AGENTS.md

Nix Flake configuration for NixOS and macOS, with home-manager and nixvim.

## Project

- Hosts: `hephaestus` (x86_64-linux), `kratos` and `helios` (aarch64-darwin).
- Channels: nixpkgs 26.11 stable plus nixpkgs-unstable. Two narrow pins sit beside
  them: `nixpkgs-brave` (Brave on Linux) and `nixpkgs-kokoro` (voice stack; the
  reason is in `flake.nix`).
- Interactive shell: Fish with Starship. Task runner: `just`.
  Agent `Bash` calls run under **zsh**, not Fish — see [Agent Shell](#agent-shell).
- Resolve the current host with `hostname -s` (or `just hosts`), never
  `scutil --get LocalHostName` — that returns `MacBook-Pro`, which is not a flake
  attribute. `nix flake show` reports `darwinConfigurations` as empty here, so do
  not use it to enumerate hosts; read `flake.nix` or run `just hosts`.

## Agent Workflow

- Format Nix changes with `just fmt`; check without rewriting via `just fmt-check`.
  `nix run .#formatter` fails — `formatter` is per-system, so it needs a system suffix.
- Before committing, run `just check`: format check, lint, pi tests, and
  `nix flake check --no-build --all-systems`. Without `--all-systems`, a Mac skips
  hephaestus as an incompatible system. `nix-instantiate --parse` is syntax-only and
  misses undefined variables after a refactor.
- The flake only sees git-tracked files. After creating a new file, `git add` it
  (staging is enough, no commit) before any `nix eval`, `nix build`, or
  `nix flake check`, or evaluation fails with `Path 'X' ... is not tracked by Git`.
  Use `just eval-host <host>` to eval any host's config without building, from either OS.
- Do not run Nix builds or rebuilds inside the Pi harness (`nix build`, `just rebuild`, `nixos-rebuild`, or `darwin-rebuild`). Ask the user to run builds outside the harness.
- See [docs/agent-reference.md](docs/agent-reference.md) for rebuild, maintenance, and merge commands.

## Agent Shell

Agent `Bash` calls run under **zsh** with `nomatch` and `EQUALS` enabled. Core tools
are BSD on macOS and GNU on Linux.

- Quote every glob passed as an argument: `--include='*.nix'`, `'.prettierrc*'`,
  `"repos/o/r/contents/f.md?ref=$SHA"`. An unmatched glob aborts the whole command
  before the binary runs (`(eval):1: no matches found:`), which looks like an empty
  result rather than an error. Prefer `rg -g '*.nix'` or the Grep tool.
- Quote separators: bare `echo ===` fails with `== not found`.
- zsh does not word-split unquoted variables. `FLAGS="-a -b"; cmd $FLAGS` passes one
  literal argument — write flags inline or use an array. `PIPESTATUS` is bash-only.
- On macOS, `stat`, `sed`, `date`, and `tar` take BSD flags: `stat -f %m`, `sed -i ''`.
  Shared scripts must work with both (see `home/gh-clone.sh`). The `update-hashes.sh`
  scripts need GNU sed, which the flake devShell (direnv) provides.
- Paths under `~/.claude/projects/` begin with `-`, which tools read as a flag.
  Pass `--` (`head -c N -- "$f"`) or prefix the glob with `./`.
- Don't read `$?` after a pipe — it is the last command's status, not the one you
  care about.

## Permissions

Claude runs unsandboxed in `auto` mode. The rules live in
`home/claude/settings.json` (the nix-managed source; `~/.claude/settings.json` is
generated and denied for editing): a deny list for force pushes and credential
reads, and `ask` rules for `git push` and the `fj` write commands. `~/.claude/settings.private.json` adds machine-specific rules, including
`ask` rules for MCP tools that change production; activation concatenates its
`deny` and `ask` lists onto the base ones. Changes need `just rebuild` plus a new
session to take effect.

- Deny patterns match anywhere in a compound command, and `*` spans spaces. One
  denied clause kills the whole command, so keep a possibly-denied read in its own
  call.
- MCP servers are not managed by this flake; they live in `~/.claude.json`, which
  holds plaintext credentials. When inspecting it, print server names and `env`
  **keys** only. Never run a bare `env`/`printenv` grep that can match a secret value.

## Layout

- `flake.nix`: inputs, system builders, shared module wiring.
- `nixos.nix` / `darwin.nix`: shared system modules.
- `litellm/`, `opensnitch.nix`: hephaestus-only system modules (LiteLLM proxy, OpenSnitch rules).
- `hosts/*.nix`: host-specific settings.
- `home/`: home-manager modules.
- `packages.nix`: shared package set.
- `pkgs/`: derivations a host installs as system packages (`callPackage` from `hosts/*.nix`).
- `home/<tool>/package.nix`: prebuilt tools, each with an `update-hashes.sh` behind
  `just update-tool <tool>`. Adding the script is enough: `update-tools`, `update`, and
  `commit-update` discover it by glob. `just update` also updates the flake lock.
  Shared builders and helpers live in `home/lib/`.
- `home/pi/`: pi extensions (TypeScript); tests in `home/pi/tests/` run via `just test`.
- `home/tests/`: tests for the scripts in `home/`, also run via `just test`.
- `home/skills/<name>/SKILL.md`: agent skills for Claude, Codex, and pi. Line 1 must be
  the opening `---` of the frontmatter, and `name` must match the directory.

## Nix Conventions

- Use lowercase filenames; prefer single words and `default.nix` for directory entries.
- Use camelCase for variables and functions; use lowercase Greek-mythology host names.
- Prefer standard dot-paths and flat dot-notation for simple enables; use nested sets for related options.
- Use `stdenv.hostPlatform.isLinux` directly for Linux-only enables; use `lib.optionals`, `lib.optionalAttrs`, or `lib.optionalString` for conditional values.
- Use `pkgs.foo` by default and `unstable.foo` only when newer packages are needed. Use `${lib.getBin pkg}/bin/name` for service binaries and `input.packages.${pkgs.stdenv.hostPlatform.system}.default` for flake inputs.
- Do not use `assert`; use `lib.mkDefault` for hardware defaults and for shared
  defaults that a host overrides.
- Keep `#` comments minimal and pragmatic; use package-list section headers and explain non-obvious settings inline.
- `packages.nix` installs on **all** hosts. Anything only one machine needs goes in
  that host's `hosts/<host>.nix`, not here.
- `nixpkgs-unstable` is a flake input, not a registry alias: `nix eval nixpkgs-unstable#foo`
  fails. Use `github:NixOS/nixpkgs/nixos-unstable#foo.version` to query it directly.
- `home.file` with `recursive = true` produces per-file symlinks into the store. Tools
  that walk a directory for manifests may ignore symlinked files (Codex does) — for
  those, use a `home.activation` entry that `cp -rL`s from the store (see `home/codex.nix`).
  Renaming such a file to disable it is undone by the next activation.
- `pi`, `claude`, and `codex` are prebuilt packages that vendor their own docs in the
  nix store; grep those rather than guessing upstream doc URLs. Note `pi` on `PATH` is
  a `writeShellScriptBin` wrapper — the real package is the store path it `exec`s.

## Commits

Commit directly to `main`; do not create feature branches or PRs for routine changes
in this repo. Never push without explicit approval.

This repo is **public**. Never commit employer-internal hostnames, org names, or repo
names into it, including values lifted from subagent output. A force push does not remove content — the orphaned blob stays fetchable.

Main branch: `main`. Use Conventional Commits: `<type>(<scope>): <summary>`.
Types are `feat`, `fix`, `chore`, `refactor`, `style`, `docs`, `ci`, and `revert`. Use imperative,
lowercase summaries without a trailing period, at most 72 characters.
