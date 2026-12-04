{
  pkgs,
  unstable,
  agora,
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
    ./litra-autotoggle.nix
    ./nix-search.nix
    ./nixvim.nix
    ./ollama.nix
    ./pi.nix
    ./tmux.nix
    ./voice.nix
  ];

  home.stateVersion = "26.05";

  home.packages = [
    # Live and past Claude, Codex and pi sessions in one TUI (`cr`)
    agora.packages.${pkgs.stdenv.hostPlatform.system}.default
  ];

  services = {
    # SSH support is handled by services.ssh-agent (see home/keepassxc-ssh-agent.nix)
    # instead: gpg-agent's ssh-agent emulation can't add/remove identities on
    # request, which KeePassXC's SSH Agent integration relies on.
    gpg-agent = {
      enable = stdenv.hostPlatform.isLinux;
      defaultCacheTtl = 3600;
      pinentry.package = pkgs.pinentry-qt;
    };
  };

  fonts.fontconfig.enable = true;

  programs = {
    home-manager.enable = true;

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
