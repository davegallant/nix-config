{
  config,
  lib,
  pkgs,
  unstable,
  hostname ? "",
  ...
}:
let
  onKratos = hostname == "kratos";
  ollamaModel = import ./lib/ollama.nix;
  ollamaBaseUrl = (import ./lib/ollama-endpoint.nix hostname).baseUrl;
  mkModel = name: context: output: {
    inherit name;
    limit = { inherit context output; };
  };
in
{
  # Global instructions, shared with Claude and Codex (voice.md is Claude-only).
  # A file link, since programs.opencode.context takes a string or path, not a derivation.
  xdg.configFile."opencode/AGENTS.md".source = import ./lib/instructions.nix { inherit pkgs; };

  # Rust TUI preview (`oc`); it bundles its own server and reads the same config.
  home.packages = [ (pkgs.callPackage ./opencode-native/package.nix { }) ];

  # Keep the client config writable for /themes and other TUI settings.
  home.activation.opencodeCli = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    seedOpencodeCli() (
      local cli="$1" source=/dev/null tmp
      local jq=${lib.getExe pkgs.jq}
      local vimcode='vimcode@git+https://github.com/oribarilan/vimcode.git#v0.19.2'

      if [ -e "$cli" ]; then
        if "$jq" -e --arg vimcode "$vimcode" '
          .theme.name != null
          and .prompt.vim == true
          and .tabs.mode == "off"
          and (any(.plugins[]?; (strings // .package) == $vimcode) | not)
        ' "$cli" >/dev/null; then
          return
        fi
        source="$cli"
      fi

      mkdir -p "$(dirname "$cli")" || return
      tmp=$(mktemp "$cli.XXXXXX") || return
      trap 'rm -f -- "$tmp"' EXIT
      "$jq" -s --arg vimcode "$vimcode" '(first // {})
        | ."$schema" //= "https://opencode.ai/v2/cli.json"
        | .theme.name //= "tokyonight"
        | .prompt.vim = true
        | .tabs.mode = "off"
        | if any(.plugins[]?; (strings // .package) == $vimcode) then
            .plugins |= map(select((strings // .package) != $vimcode))
          else .
          end' "$source" > "$tmp" || return
      mv -f -- "$tmp" "$cli"
    )
    run seedOpencodeCli ${lib.escapeShellArg "${config.xdg.configHome}/opencode/cli.json"}
  '';

  programs.opencode = {
    enable = true;
    package = unstable.opencode;
    validateFiles.config = true;

    # Claude-Code-parity slash commands (/plan, /recap, /security-review,
    # /simplify, /verify).
    commands = ./opencode/commands;

    # Skills aren't declared here: opencode discovers ~/.agents/skills, which
    # codex.nix materializes (see home/lib/skillset.nix).
    settings = {
      model = if onKratos then "litellm/gpt-6.2-sol" else "openai/gpt-6.1-terra";
      update = "disable";
      share = "disabled";

      permissions = [
        {
          action = "external_directory";
          resource = "*";
          effect = "ask";
        }
      ]
      ++
        map
          (resource: {
            action = "shell";
            inherit resource;
            effect = "ask";
          })
          [
            "git push *"
            "git -C * push *"
            "git reset *--hard*"
            "git -C * reset *--hard*"
            "git clean *"
            "git -C * clean *"
            "git checkout ."
            "git checkout -- *"
            "git checkout * -- *"
            "git -C * checkout ."
            "git -C * checkout *-- *"
            "git restore *"
            "git -C * restore *"
            "git stash drop *"
            "git stash clear *"
            "fj dispatch *"
            "fj pr-create *"
            "fj comment *"
          ]
      ++
        map
          (resource: {
            action = "read";
            inherit resource;
            effect = "deny";
          })
          [
            "~/.aws/*"
            "~/.azure/*"
            "~/.claude.json"
            "~/.codex/auth.json"
            "~/.config/fish/private.fish"
            "~/.config/fish/work.fish"
            "~/.config/gcloud/*"
            "~/.config/gh/*"
            "~/.config/op/*"
            "~/.docker/config.json"
            "~/.gnupg/*"
            "~/.local/share/opencode/auth.json"
            "~/.netrc"
            "~/.npmrc"
            "~/.password-store/*"
            "~/.ssh/*"
            "~/.terraform.d/*"
            "~/Library/Application Support/Bitwarden CLI/*"
            "~/Library/Keychains/*"
            "/etc/shadow"
          ];

      providers = {
        # Deny by default: OpenRouter may only route to these US hosts, so no
        # request reaches a Chinese provider.
        openrouter.body.provider = {
          only = [
            "anthropic"
            "openai"
            "amazon-bedrock"
            "google-vertex"
            "azure"
            "together"
            "fireworks"
            "deepinfra"
            "baseten"
          ];
          allow_fallbacks = false;
        };
        ollama = {
          name = "Ollama (kratos)";
          package = "@ai-sdk/openai-compatible";
          settings = {
            baseURL = ollamaBaseUrl;
            apiKey = "ollama";
          };
          models.${ollamaModel.id} = {
            inherit (ollamaModel) name;
            limit = {
              context = ollamaModel.contextWindow;
              output = ollamaModel.maxTokens;
            };
            capabilities.input = ollamaModel.input;
          };
        };
      }
      // lib.optionalAttrs onKratos {
        # The gateway URL and key come from the environment, keeping them out
        # of this public repo.
        litellm = {
          name = "LiteLLM";
          package = "@ai-sdk/openai";
          env = [ "LITELLM_API_KEY" ];
          settings.baseURL = "{env:LITELLM_BASE_URL}/v1";
          models = {
            "gpt-6.2-sol" = mkModel "GPT-6.2 Sol (litellm)" 922000 128000;
            gpt-6-luna = mkModel "GPT-6 Luna (litellm)" 922000 128000;
            gemini-4-argon = mkModel "Gemini 4 Argon (litellm)" 1048576 65536;
          };
        };
      };
    };
  };
}
