{
  lib,
  pkgs,
  pvectl,
  unstable,
  username,
  ...
}:
{
  networking.hostName = "helios";

  environment.systemPackages = [
    pkgs.bitwarden-cli
    (pkgs.callPackage ../home/vpngate/package.nix { })
    unstable.argocd
    (unstable.callPackage ../home/talosctl/package.nix { })
    pvectl.packages.${pkgs.stdenv.hostPlatform.system}.default
  ];

  home-manager.users.${username}.imports = [
    ../home/retroarch.nix
    ../home/ryujinx.nix
  ];

  system.defaults.dock = {
    persistent-apps = [
      "/Applications/Rex.app"
      "/Applications/Brave Browser.app"
      "/Applications/Obsidian.app"
      "/Applications/Signal.app"
      "/Applications/Line.app"
      "/System/Applications/Messages.app"
      "/System/Applications/Phone.app"
    ];
  };

  homebrew.casks = lib.mkAfter [
    "bitwarden"
    "blender"
    "heroic"
    "librewolf"
    "prismlauncher"
    "moonlight"
    "retroarch-metal"
    "signal"
    "steam"
    "transmission"
    "zoom"
  ];
}
