{ lib, pkgs, ... }:
let
  stripClaudeTrailers = pkgs.writeShellApplication {
    name = "strip-claude-trailers";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gnugrep
    ];
    # No errexit: the hook must never block a commit.
    bashOptions = [ ];
    text = builtins.readFile ./strip-claude-trailers.sh;
  };
in
{
  programs = {
    git = {
      enable = true;

      lfs.enable = true;

      settings = {
        user.name = "Dave Gallant";
        user.email = "davegallant@gmail.com";
        user.signingkey = "67EBD8C0EA1D7EA8";
        commit.gpgsign = true;
        tag.gpgsign = true;
        alias = {
          c = "commit";
          cm = "commit -m";
          ca = "commit --amend";
          cane = "commit --amend --no-edit";
          cb = "checkout -b";
          cmp = "! git checkout main && git pl";
          co = "checkout";
          p = "push origin";
          pl = "! git pull origin $(git rev-parse --abbrev-ref HEAD)";
          pom = "pull origin main";
        };
        push = {
          default = "current";
        };
        pull = {
          rebase = true;
        };
        # A config hook (git 2.54+) runs alongside each repo's own hooks;
        # core.hooksPath would replace them.
        hook.strip-claude-trailers = {
          event = "commit-msg";
          command = lib.getExe stripClaudeTrailers;
        };
      };

      includes = [ { path = "~/.config/git/config-local"; } ];

    };
  };
}
