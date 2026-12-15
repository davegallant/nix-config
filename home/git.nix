_: {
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
      };

      includes = [ { path = "~/.config/git/config-local"; } ];

    };
  };
}
