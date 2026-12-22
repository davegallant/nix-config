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
          settings = {
            source_directories = [ "/home/dave" ];
            repositories = [
              {
                path = "/mnt/tank/backups/hephaestus";
                label = "tank";
              }
            ];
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
            keep_daily = 7;
            keep_weekly = 4;
            keep_monthly = 6;
            # An empty list still runs borgmatic's default checks on every backup
            checks = [
              {
                name = "repository";
                frequency = "1 month";
              }
              {
                name = "archives";
                frequency = "1 month";
              }
            ];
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
      Unit.StartLimitIntervalSec = "2h";
      Unit.StartLimitBurst = 5;
      Service = {
        Type = "oneshot";
        Environment = "BORG_UNKNOWN_UNENCRYPTED_REPO_ACCESS_IS_OK=yes";
        ExecStart = "${pkgs.borgmatic}/bin/borgmatic --verbosity -1";
        # The NFS mount can stall right after resume, when the missed timer fires
        Restart = "on-failure";
        RestartSec = "5min";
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
