{
  config,
  hostname ? "",
  lib,
  ...
}:
let
  ollamaModel = import ./lib/ollama.nix;
  ollamaEndpoint = import ./lib/ollama-endpoint.nix hostname;
  port = toString ollamaEndpoint.port;
  tailscaleLog = "${config.home.homeDirectory}/Library/Logs/ollama-tailscale.log";
in
{
  launchd.agents.ollama = lib.mkIf (hostname == "kratos") {
    enable = true;
    config = {
      Label = "com.ollama.ollama";
      ProgramArguments = [
        "/opt/homebrew/opt/ollama/bin/ollama"
        "serve"
      ];
      EnvironmentVariables = {
        HOME = config.home.homeDirectory;
        OLLAMA_CONTEXT_LENGTH = toString ollamaModel.contextWindow;
        OLLAMA_FLASH_ATTENTION = "1";
        OLLAMA_HOST = "127.0.0.1:${port}";
        OLLAMA_KEEP_ALIVE = "-1";
        OLLAMA_KV_CACHE_TYPE = "q8_0";
      };
      KeepAlive = true;
      ProcessType = "Background";
      RunAtLoad = true;
      StandardErrorPath = "${config.home.homeDirectory}/Library/Logs/ollama.log";
      StandardOutPath = "${config.home.homeDirectory}/Library/Logs/ollama.log";
      WorkingDirectory = "/opt/homebrew/var";
    };
  };

  # Ollama has no auth, so it listens on localhost and only the tailnet can reach it.
  # Tailscale keeps the --bg config; this sets it at login, retrying until it is up.
  launchd.agents.ollama-tailscale = lib.mkIf (hostname == "kratos") {
    enable = true;
    config = {
      ProgramArguments = [
        "/Applications/Tailscale.app/Contents/MacOS/Tailscale"
        "serve"
        "--bg"
        "--tcp=${port}"
        "tcp://127.0.0.1:${port}"
      ];
      # Run the app binary as the CLI instead of opening the GUI
      EnvironmentVariables.TAILSCALE_BE_CLI = "1";
      KeepAlive.SuccessfulExit = false;
      ProcessType = "Background";
      RunAtLoad = true;
      StandardErrorPath = tailscaleLog;
      StandardOutPath = tailscaleLog;
    };
  };
}
