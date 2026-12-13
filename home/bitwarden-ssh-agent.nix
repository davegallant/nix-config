{ config, ... }:
{
  # Bitwarden's desktop app serves its SSH agent on this socket once
  # Settings > "Enable SSH agent" is on. Keys stay in the vault, so no
  # separate ssh-agent process is needed.
  home.sessionVariables.SSH_AUTH_SOCK = "${config.home.homeDirectory}/.bitwarden-ssh-agent.sock";

  # Plasma sources every *.sh dropped here before starting any session
  # component, so this reaches GUI-launched apps. Shell startup files get
  # the variable from home.sessionVariables above.
  xdg.configFile."plasma-workspace/env/ssh-agent.sh".text = ''
    export SSH_AUTH_SOCK="$HOME/.bitwarden-ssh-agent.sock"
  '';
}
