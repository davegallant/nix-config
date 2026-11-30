{
  pkgs,
  lib,
  hostname,
  ...
}:
{
  config = lib.mkIf (hostname == "hephaestus") {
    programs.borgmatic = {
      enable = true;
      backups = {
        hephaestus = {
          location = {
            sourceDirectories = [ "/home/dave" ];
            repositories = [
              {
                path = "/mnt/tank/backups/hephaestus";
                label = "tank";
              }
            ];
            extraConfig = {
              exclude_caches = true;
              umask = 0022;
              exclude_patterns = [
                "/home/dave/.cache"
                "/home/dave/.local/share/Steam"
                "/home/dave/.local/share/Trash"
                "/home/dave/.local/share/baloo"
                "/home/dave/.local/share/containers"
                "/home/dave/.local/share/flatpak"
                "/home/dave/.local/share/lutris"
                "/home/dave/.local/share/mcpelauncher"
                "/home/dave/.local/share/umu"
                "/home/dave/.local/share/vermouth"
                "/home/dave/.local/state/Heroic"
                "/home/dave/.npm"
                "/home/dave/.var"
                "/home/dave/Downloads/Games"
                "/home/dave/Games"
                "/home/dave/Unity/Hub/Editor"
                "/home/dave/libvirt"
                "sh:/home/dave/src/**/.venv"
                "sh:/home/dave/src/**/node_modules"
              ];
            };
          };
          retention = {
            keepDaily = 7;
            keepWeekly = 4;
            keepMonthly = 6;
          };
          hooks.extraConfig = {
            commands = [
              {
                after = "repository";
                when = [ "create" ];
                states = [ "finish" ];
                run = [
                  "notify-send 'Borgmatic' 'Backup completed successfully'"
                ];
              }
              {
                after = "repository";
                when = [ "create" ];
                states = [ "fail" ];
                run = [
                  "notify-send -u critical 'Borgmatic' 'Backup FAILED'"
                ];
              }
            ];
          };
        };
      };
    };

    systemd.user.services.borgmatic = {
      Unit.Description = "borgmatic backup";
      Unit.X-RestartIfChanged = false;
      Service = {
        Type = "oneshot";
        Environment = "BORG_UNKNOWN_UNENCRYPTED_REPO_ACCESS_IS_OK=yes";
        ExecStart = "${pkgs.borgmatic}/bin/borgmatic --verbosity -1";
      };
    };

    systemd.user.timers.borgmatic = {
      Unit.Description = "borgmatic backup timer";
      Timer = {
        OnCalendar = "02:00";
        Persistent = true;
      };
      Install.WantedBy = [ "timers.target" ];
    };
  };
}
