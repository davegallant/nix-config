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
