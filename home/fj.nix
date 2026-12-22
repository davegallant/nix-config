{ pkgs, ... }:
{
  # Forgejo client for agents (see instructions/forgejo.md).
  # FORGEJO_TOKEN (read) and FORGEJO_WRITE_TOKEN come from ~/.config/fish/private.fish.
  home.packages = [
    (pkgs.writeShellApplication {
      name = "fj";
      runtimeInputs = [
        pkgs.curl
        pkgs.jq
      ];
      text = builtins.readFile ./fj.sh;
    })
  ];
}
