{
  lib,
  pkgs,
  hostname,
  mattpocockSkills,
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
  home.file.".claude/rules/links.md".source = ./instructions/links.md;
  home.file.".claude/rules/voice.md".source = ./instructions/voice.md;
  home.file.".claude/rules/commits.md".source = ./instructions/commits.md;
  home.file.".claude/rules/hop.md".source = ./instructions/hop.md;
  home.file.".claude/rules/forgejo.md".source = ./instructions/forgejo.md;

  home.file.".claude/skills" = {
    source = skills;
    recursive = true;
  };

  # Keep machine-specific MCP permissions in the untracked private overlay.
  # Merge two JSON files (deep merge, second overrides first) into a target.
  # If the overlay is missing, fall back to the base unchanged. jq's `*`
  # replaces arrays, so allow, deny and ask lists are concatenated: an overlay can add
  # rules but never drop the base ones.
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
        ' "$base" "$overlay" > "$tmp"
      elif [ -f "$overlay" ]; then
        cp "$overlay" "$tmp"
      else
        cp "$base" "$tmp"
      fi
      # Claude saves its auto mode setup answers here; keep them across rebuilds
      # unless the base or overlay sets autoMode.
      if ${lib.getExe pkgs.jq} -e '.autoMode' "$target" >/dev/null 2>&1; then
        ${lib.getExe pkgs.jq} --slurpfile live "$target" \
          '{autoMode: $live[0].autoMode} + .' "$tmp" > "$tmp.new"
        mv "$tmp.new" "$tmp"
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
