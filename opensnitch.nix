{
  lib,
  pkgs,
  unstable,
  ...
}:
let
  # Enum values are indexes into the UI's preference dropdowns
  uiSettings = pkgs.writeText "opensnitch-ui-settings.conf" (
    lib.generators.toINI { } {
      global = {
        default_action = 1; # allow
        default_duration = 7; # until restart
        default_popup_position = 2; # bottom right
        default_timeout = 10;
        disable_popups = false;
      };
      notifications.enabled = true;
    }
  );
in
{
  # Unmatched connections are allowed. While the UI runs, its own defaults replace
  # DefaultAction: a popup holds each one for default_timeout seconds, then allows it
  environment.systemPackages = [ pkgs.opensnitch-ui ];
  environment.etc."xdg/autostart/opensnitch_ui.desktop".source =
    "${pkgs.opensnitch-ui}/share/applications/opensnitch_ui.desktop";

  # The UI rewrites settings.conf, so set only these keys instead of linking the file.
  # kwriteconfig6 corrupts the Qt-escaped window state in it; crudini leaves it alone
  home-manager.users.dave = { lib, ... }: {
    home.activation.opensnitchUi = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      run mkdir -p "$HOME/.config/opensnitch"
      run touch "$HOME/.config/opensnitch/settings.conf"
      run ${lib.getExe pkgs.crudini} --ini-options=nospace --merge \
        "$HOME/.config/opensnitch/settings.conf" < ${uiSettings}
    '';
  };

  services.opensnitch = {
    enable = true;
    settings.DefaultAction = "allow";
    rules = {
      avahi-ipv4 = {
        name = "Allow avahi daemon IPv4";
        enabled = true;
        action = "allow";
        duration = "always";
        operator = {
          type = "list";
          operand = "list";
          list = [
            {
              type = "simple";
              operand = "process.path";
              sensitive = false;
              data = "${lib.getBin pkgs.avahi}/bin/avahi-daemon";
            }
            {
              type = "network";
              operand = "dest.network";
              data = "224.0.0.0/24";
            }
          ];
        };
      };
      systemd-timesyncd = {
        name = "systemd-timesyncd";
        enabled = true;
        action = "allow";
        duration = "always";
        operator = {
          type = "simple";
          sensitive = false;
          operand = "process.path";
          data = "${lib.getBin pkgs.systemd}/lib/systemd/systemd-timesyncd";
        };
      };
      systemd-resolved = {
        name = "systemd-resolved";
        enabled = true;
        action = "allow";
        duration = "always";
        operator = {
          type = "simple";
          sensitive = false;
          operand = "process.path";
          data = "${lib.getBin pkgs.systemd}/lib/systemd/systemd-resolved";
        };
      };
      localhost = {
        name = "Allow all localhost";
        enabled = true;
        action = "allow";
        duration = "always";
        operator = {
          type = "regexp";
          operand = "dest.ip";
          sensitive = false;
          data = "^(127\\.0\\.0\\.1|::1)$";
          list = [ ];
        };
      };
      nix-update = {
        name = "Allow Nix";
        enabled = true;
        action = "allow";
        duration = "always";
        operator = {
          type = "list";
          operand = "list";
          list = [
            {
              type = "simple";
              sensitive = false;
              operand = "process.path";
              data = "${lib.getBin pkgs.nix}/bin/nix";
            }
            {
              type = "regexp";
              operand = "dest.host";
              sensitive = false;
              data = "^(([a-z0-9|-]+\\.)*github\\.com|([a-z0-9|-]+\\.)*nixos\\.org)$";
            }
          ];
        };
      };
      tailscaled = {
        name = "Allow tailscaled";
        enabled = true;
        action = "allow";
        duration = "always";
        operator = {
          type = "simple";
          sensitive = false;
          operand = "process.path";
          data = "${lib.getBin unstable.tailscale}/bin/tailscaled";
        };
      };
      ssh-github = {
        name = "Allow SSH to github";
        enabled = true;
        action = "allow";
        duration = "always";
        operator = {
          type = "list";
          operand = "list";
          list = [
            {
              type = "simple";
              sensitive = false;
              operand = "process.path";
              data = "${lib.getBin pkgs.openssh}/bin/ssh";
            }
            {
              type = "simple";
              operand = "dest.host";
              sensitive = false;
              data = "github.com";
            }
          ];
        };
      };
    };
  };
}
