{
  pkgs,
  unstable,
  lobby,
  ...
}:
let
  inherit (pkgs) stdenv;
in
{
  imports = [
    ./borgmatic.nix
    ./claude.nix
    ./codex.nix
    ./coteditor.nix
    ./fish.nix
    ./fj.nix
    ./ghostty.nix
    ./git.nix
    ./gui.nix
    ./gh-clone.nix
    ./gh-dash.nix
    ./hunk.nix
    ./k9s.nix
    ./kubectl.nix
    ./litra-autotoggle.nix
    ./nix-search.nix
    ./nixvim.nix
    ./ollama.nix
    ./opencode.nix
    ./tmux.nix
    ./voice.nix
  ];

  home.stateVersion = "26.05";

  home.packages = [
    # Live and past Claude and Codex sessions in one TUI (`cr`)
    lobby.packages.${pkgs.stdenv.hostPlatform.system}.default
    pkgs.nodejs
  ];

  services = {
    # SSH agent is Bitwarden's (see home/bitwarden-ssh-agent.nix), not gpg-agent's.
    gpg-agent = {
      enable = stdenv.hostPlatform.isLinux;
      defaultCacheTtl = 3600;
      pinentry.package = pkgs.pinentry-qt;
    };
  };

  fonts.fontconfig.enable = true;

  programs = {
    home-manager.enable = true;

    # Supply-chain hardening: skip releases younger than 7 days and fail
    # installs whose dependency install scripts are not allow-listed.
    npm = {
      enable = true;
      package = null; # nodejs is installed below
      settings = {
        min-release-age = 7;
        strict-allow-scripts = true;
      };
    };

    man.enable = stdenv.hostPlatform.isLinux;

    direnv = {
      enable = true;
      nix-direnv.enable = true;
    };

    atuin = {
      enable = true;
      enableFishIntegration = true;
    };

    go = {
      enable = true;
      package = unstable.go;
    };

    fzf = {
      enable = true;
      # atuin owns Ctrl-R
      historyWidget.command = "";
    };

    yazi = {
      enable = true;
      enableFishIntegration = true;
    };

    zoxide = {
      enable = true;
      enableFishIntegration = true;
    };
  };
}
