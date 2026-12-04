{
  lib,
  pkgs,
  agentStuff,
  hostname ? "",
  ...
}:
let
  pi-pkg = pkgs.callPackage ./pi/package.nix {
    inherit (pkgs) python3;
  };

  # Fetched by hash instead of `npm:pi-vimmode@...`, which pi would install at
  # runtime with no integrity check. It has no dependencies or install scripts.
  piVimmode = pkgs.fetchzip {
    url = "https://registry.npmjs.org/pi-vimmode/-/pi-vimmode-0.9.0.tgz";
    hash = "sha256-SeuRnbmry10i0apZjIAT18CWcGeWY7bV5O8rXrAAVm0=";
  };

  onKratos = hostname == "kratos";
  modelProvider = if onKratos then "litellm" else "openrouter";
  lunaModel = if onKratos then "gpt-6-luna" else "openai/gpt-6-luna";
  defaultModel = "anthropic/claude-haiku-5.5";
  ollamaModel = import ./lib/ollama.nix;
  ollamaBaseUrl = (import ./lib/ollama-endpoint.nix hostname).baseUrl;

  mkModel =
    id: name: limits:
    {
      inherit id name;
      reasoning = true;
      input = [
        "text"
        "image"
      ];
    }
    // limits;
  gpt6Limits = {
    contextWindow = 1050000;
    maxTokens = 128000;
  };

  modelsTemplate = pkgs.writeText "pi-models.json" (
    builtins.toJSON {
      providers = {
        ollama = {
          baseUrl = ollamaBaseUrl;
          api = "openai-completions";
          apiKey = "ollama";
          compat = {
            supportsDeveloperRole = false;
            supportsReasoningEffort = false;
          };
          models = [ ollamaModel ];
        };
        openrouter = {
          # Deny by default: OpenRouter may only route to these US hosts, so
          # no request reaches a Chinese provider. Applies to every OpenRouter
          # model except Claude (anthropic-messages), whose hosts are all US.
          compat.openRouterRouting = {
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
          models = [
            (mkModel "openai/gpt-6-luna" "GPT-6 Luna (OpenRouter)" gpt6Limits)
            (mkModel "deepseek/deepseek-v4.1-flash" "DeepSeek V4.1 Flash (OpenRouter)" {
              contextWindow = 1048576;
              maxTokens = 1048576;
            })
            (mkModel "z-ai/glm-5.3" "GLM 5.3 (OpenRouter)" {
              input = [ "text" ];
              contextWindow = 1048576;
              maxTokens = 131072;
            })
          ];
        };
      }
      // lib.optionalAttrs onKratos {
        litellm = {
          # Resolve the private gateway URL at launch, outside the Nix store.
          baseUrl = "";
          api = "openai-responses";
          apiKey = "$LITELLM_API_KEY";
          # Cost is left unset until authoritative gateway pricing is available.
          models = [
            (mkModel lunaModel "GPT-6 Luna (litellm)" gpt6Limits)
            (mkModel "gemini-4-argon" "Gemini 4 Argon (litellm)" {
              contextWindow = 1048576;
              maxTokens = 65536;
            })
          ];
        };
      };
    }
  );

  pi-wrapper = pkgs.writeShellScriptBin "pi" ''
    set -euo pipefail
    export PI_SKIP_VERSION_CHECK=1

    case "''${1:-}" in
      -h|--help|-v|--version)
        exec ${pi-pkg}/bin/pi "$@"
        ;;
    esac

    agent_dir="''${PI_CODING_AGENT_DIR:-$HOME/.pi/agent}"
    models_file="$agent_dir/models.json"
    models_source=${modelsTemplate}
    temporary_models=""

    cleanup() {
      if [[ -n "$temporary_models" && -e "$temporary_models" ]]; then
        ${pkgs.coreutils}/bin/rm -- "$temporary_models"
      fi
    }
    trap cleanup EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM

    ${lib.optionalString onKratos ''
      : "''${LITELLM_BASE_URL:?LITELLM_BASE_URL must be set}"
      : "''${LITELLM_API_KEY:?LITELLM_API_KEY must be set}"
      litellm_base_url="''${LITELLM_BASE_URL%/}"
      if [[ "$litellm_base_url" != */v1 ]]; then
        litellm_base_url="$litellm_base_url/v1"
      fi

      gateway_hash="$(printf '%s' "$litellm_base_url" | ${pkgs.coreutils}/bin/sha256sum)"
      gateway_hash="''${gateway_hash%% *}"
      models_cache="$agent_dir/cache/models/${builtins.baseNameOf (toString modelsTemplate)}"
      models_source="$models_cache/$gateway_hash.json"

      if [[ ! -s "$models_source" ]]; then
        ${pkgs.coreutils}/bin/mkdir -p -m 700 "$models_cache"
        temporary_models="$(${pkgs.coreutils}/bin/mktemp "$models_cache/.models.XXXXXXXX")"
        ${pkgs.jq}/bin/jq --arg baseUrl "$litellm_base_url" \
          '.providers.litellm.baseUrl = $baseUrl' ${modelsTemplate} > "$temporary_models"
        ${pkgs.coreutils}/bin/mv -- "$temporary_models" "$models_source"
        temporary_models=""
      fi
    ''}

    if ! ${pkgs.diffutils}/bin/cmp -s "$models_source" "$models_file"; then
      ${pkgs.coreutils}/bin/mkdir -p -m 700 "$agent_dir"
      temporary_models="$(${pkgs.coreutils}/bin/mktemp "$agent_dir/.models.XXXXXXXX")"
      ${pkgs.coreutils}/bin/cp -- "$models_source" "$temporary_models"
      ${pkgs.coreutils}/bin/mv -- "$temporary_models" "$models_file"
      temporary_models=""
    fi

    exec ${pi-pkg}/bin/pi "$@"
  '';
in
{
  config = {
    home.packages = [
      pi-wrapper
      pkgs.nodejs # required for pi to install git packages (npm install)
    ];

    home.file.".pi/agent/extensions/statusline.ts".source = ./pi/statusline.ts;

    # Rings the bell on agent_end so Ghostty flags the tab (see ghostty.nix).
    home.file.".pi/agent/extensions/bell.ts".source = ./pi/bell.ts;

    # Prevent rare, oversized read/bash results from inflating every later turn.
    home.file.".pi/agent/extensions/token-budget.ts".source = ./pi/token-budget.ts;

    home.file.".pi/agent/extensions/litellm-compat.ts".source = ./pi/litellm-compat.ts;

    # Attaches image paths in the prompt as real image content on submit, so
    # Ctrl+V pastes reach the model directly instead of costing a `read` call.
    home.file.".pi/agent/extensions/image-paste.ts".source = ./pi/image-paste.ts;

    # AskUserQuestion equivalent: lets the model stop and offer choices mid-task.
    # Vendored from pi's bundled examples, plus promptGuidelines and a
    # sequential execution mode. Distinct from /answer (agent-stuff), which
    # extracts questions after the fact.
    home.file.".pi/agent/extensions/questionnaire.ts".source = ./pi/questionnaire.ts;

    # Global instructions, shared with Claude and Codex (voice.md is Claude-only).
    home.file.".pi/agent/AGENTS.md".source = pkgs.concatText "AGENTS.md" [
      ./instructions/links.md
      ./instructions/commits.md
      ./instructions/reviews.md
      ./instructions/hop.md
      ./instructions/forgejo.md
    ];

    # Claude-Code-parity prompt templates (/plan, /recap, /security-review,
    # /simplify, /verify). Pi auto-discovers templates in ~/.pi/agent/prompts/*.md.
    home.file.".pi/agent/prompts" = {
      source = ./pi/prompts;
      recursive = true;
    };

    home.file.".pi/agent/settings.json".text = builtins.toJSON {
      defaultProvider = "openrouter";
      inherit defaultModel;
      defaultThinkingLevel = "medium";
      modelThinkingLevels."openrouter/${defaultModel}" = "medium";
      thinkingBudgets = {
        low = 1024;
        medium = 4096;
        high = 8192;
      };
      # Compact before long tool-heavy sessions repeatedly replay their history.
      compaction = {
        reserveTokens = 13600;
        keepRecentTokens = 20000;
      };
      collapseChangelog = true;
      # Like codex's code_mode_host: one script batches tool calls and filters
      # their output, cutting round trips that each replay the whole context.
      defaultTools = [ "+codemode" ];
      # Flags large prompt-cache misses (prefix changes, cold caches).
      showCacheMissNotices = true;
      enabledModels = [
        "ollama/${ollamaModel.id}"
        "${modelProvider}/${lunaModel}"
        "openrouter/deepseek/deepseek-v4.1-flash"
        "openrouter/z-ai/glm-5.3"
        "openrouter/anthropic/claude-opus-5.5"
        "openrouter/anthropic/claude-haiku-5.5"
      ]
      ++ lib.optionals onKratos [
        "litellm/gemini-4-argon"
      ];
      # Skills (home/skills + obra/superpowers + a few from
      # mattpocock/skills) aren't declared here: pi auto-discovers
      # ~/.agents/skills, which codex.nix materializes from the same pins (see
      # home/lib/skillset.nix). Declaring any of them
      # again as a package source clones a second, independently-drifting
      # copy and produces startup "skill conflict" collision warnings.
      packages = [
        {
          # flake input (hash-locked in flake.lock) instead of a git: source, which pi
          # clones at runtime unverified. Local sources get no npm install; these
          # extensions import only node built-ins and pi-provided packages.
          source = "${agentStuff}";
          skills = [ ];
          extensions = [
            "extensions/btw.ts"
            "extensions/continue.ts"
            "extensions/files.ts"
            "extensions/notify.ts"
            "extensions/review.ts"
            "extensions/subagent.ts"
            "extensions/whimsical.ts"
          ];
        }
        { source = "${piVimmode}"; }
      ];
    };
  };
}
