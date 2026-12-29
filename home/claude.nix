{
  lib,
  pkgs,
  hostname,
  mattpocockSkills,
  superpowers,
  ...
}:
let
  claude-code = pkgs.callPackage ./claude/package.nix { };
  # Non-kratos hosts show the 5h/weekly plan usage in the statusline.
  # The model is ANTHROPIC_MODEL in fish.nix.
  isKratos = hostname == "kratos";
  baseSettings = pkgs.writeText "claude-settings.json" (
    builtins.toJSON (
      lib.recursiveUpdate (lib.importJSON ./claude/settings.json) (
        lib.optionalAttrs (!isKratos) {
          statusLine.command = "CLAUDE_STATUSLINE_USAGE=1 bash ~/.claude/statusline-command.sh";
        }
      )
    )
  );
  skills = import ./lib/skillset.nix {
    inherit pkgs mattpocockSkills;
  };
in
{
  home.packages = [
    claude-code
  ];

  home.file.".claude/statusline-command.sh" = {
    source = ./claude/statusline-command.sh;
    executable = true;
  };

  home.file.".claude/bell.sh" = {
    source = ./claude/bell.sh;
    executable = true;
  };

  home.file.".claude/agents" = {
    source = ./claude/agents;
    recursive = true;
  };

  # User-level rules load into every session, unlike skills which load on demand.
  home.file.".claude/rules" = {
    source = ./instructions;
    recursive = true;
  };

  home.file.".claude/skills" = {
    source = skills;
    recursive = true;
  };

  # A plugin in the skills directory loads with its hooks, so Claude uses the same
  # flake-locked superpowers as Codex and opencode instead of a marketplace install.
  home.file.".claude/skills/superpowers".source = superpowers;

  # Keep machine-specific MCP permissions in the untracked private overlay.
  # Merge two JSON files (deep merge, second overrides first) into a target.
  # If the overlay is missing, fall back to the base unchanged. jq's `*`
  # replaces arrays, so the permissions and autoMode lists are concatenated: an overlay
  # can add rules but never drop the base ones. Only autoMode lists that a file sets are
  # written, because an empty one would replace Claude's built-in defaults.
  home.activation.claudeSettings = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    mergeJson() {
      local target="$1" base="$2" overlay="$3"
      local tmp
      tmp=$(mktemp)
      if [ -f "$base" ] && [ -f "$overlay" ]; then
        ${lib.getExe pkgs.jq} -s '
          . as [$base, $overlay]
          | ($base * $overlay)
          | .permissions.allow =
              (($base.permissions.allow // []) + ($overlay.permissions.allow // []) | unique)
          | .permissions.deny =
              (($base.permissions.deny // []) + ($overlay.permissions.deny // []) | unique)
          | .permissions.ask =
              (($base.permissions.ask // []) + ($overlay.permissions.ask // []) | unique)
          | reduce (($overlay.autoMode // {}) | to_entries[] | select(.value | type == "array")) as $e
              (.; .autoMode[$e.key] = (($base.autoMode[$e.key] // []) + $e.value | unique))
        ' "$base" "$overlay" > "$tmp"
      elif [ -f "$overlay" ]; then
        cp "$overlay" "$tmp"
      else
        cp "$base" "$tmp"
      fi
      run chmod u+w "$target" 2>/dev/null || true
      run mv "$tmp" "$target"
    }

    run mkdir -p "$HOME/.claude"
    run chmod u+w "$HOME/.claude" 2>/dev/null || true

    # ~/.claude/settings.json: nix-managed base + optional private overlay
    mergeJson "$HOME/.claude/settings.json" \
      "${baseSettings}" \
      "$HOME/.claude/settings.private.json"
  '';
}
