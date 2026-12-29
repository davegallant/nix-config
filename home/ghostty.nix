{
  lib,
  pkgs,
  ...
}:
let
  darwinConfig = ''
    # explicit bind works around cmd+v not pasting into the search bar (ghostty#10749)
    keybind = super+v=paste_from_clipboard
    # cmd+c falls through to the app when nothing is selected
    keybind = performable:super+c=copy_to_clipboard

    # left Option sends Alt (Claude's option+p, option+t); right Option still types special characters
    macos-option-as-alt = left
    macos-titlebar-style = tabs
  '';

  # Dropdown terminal from any app. KDE registers it through the GlobalShortcuts
  # portal (approve it once) and needs the background service in nixos.nix.
  # Not on macOS, where Rex owns Option+backtick.
  linuxConfig = ''
    keybind = global:alt+grave_accent=toggle_quick_terminal
    quick-terminal-size = 75%, 1200px
  '';
in
{
  xdg.configFile."ghostty/config".text = ''
    command = /run/current-system/sw/bin/fish
    font-size = ${if pkgs.stdenv.hostPlatform.isDarwin then "16" else "12"}
    clipboard-trim-trailing-spaces = true
    mouse-hide-while-typing = true
    ${lib.optionalString pkgs.stdenv.hostPlatform.isLinux "async-backend = epoll"}
    # Linux default binds ctrl+enter to fullscreen; pass it through to the app
    ${lib.optionalString pkgs.stdenv.hostPlatform.isLinux "keybind = ctrl+enter=unbind"}

    # Agents (claude, codex, pi) ring the bell when they finish or need input:
    # 🔔 in the tab title, a border on the pane, and a Dock bounce on macOS.
    # On Linux, the bell features steal focus from the active window, so they're off.
    bell-features = ${
      if pkgs.stdenv.hostPlatform.isDarwin then
        "no-system,no-audio,attention,title,border"
      else
        "no-system,no-audio,no-attention"
    }
    unfocused-split-opacity = 0.85

    # Desktop notification when a long command finishes in an unfocused pane.
    # Off on Linux: the notification pulls focus to the window on KDE.
    notify-on-command-finish = ${if pkgs.stdenv.hostPlatform.isDarwin then "unfocused" else "never"}

    # Copy Ghostty's terminfo and TERM fallback to SSH hosts, so remotes
    # don't fail with "unknown terminal xterm-ghostty"
    shell-integration-features = cursor,title,path,ssh-env,ssh-terminfo

    # Restore tabs and splits on every relaunch, not only after a crash
    # (macOS-only; the default follows the system "close windows" setting)
    window-save-state = always

    # Dump scrollback to a file and open it in the editor
    keybind = ctrl+shift+o=write_scrollback_file:open

    ${lib.optionalString pkgs.stdenv.hostPlatform.isLinux linuxConfig}
    ${lib.optionalString pkgs.stdenv.hostPlatform.isDarwin darwinConfig}
  '';
}
