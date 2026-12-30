{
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
      model = if onKratos then "litellm/gpt-6.2-sol" else "openrouter/openai/gpt-6-luna";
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
          models.${ollamaModel.id} =
            mkModel ollamaModel.name ollamaModel.contextWindow ollamaModel.maxTokens
            // {
              capabilities.input = ollamaModel.input;
            };
        };
      }
      // lib.optionalAttrs onKratos {
        # /connect saves the gateway URL and credentials for the shared server.
        litellm = {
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
