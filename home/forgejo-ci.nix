{ pkgs, ... }:
{
  # Read-only Forgejo Actions client for agents (see instructions/forgejo.md).
  # FORGEJO_TOKEN comes from ~/.config/fish/private.fish.
  home.packages = [
    (pkgs.writeShellApplication {
      name = "forgejo-ci";
      runtimeInputs = [
        pkgs.curl
        pkgs.jq
      ];
      text = builtins.readFile ./forgejo-ci.sh;
    })
  ];
}
