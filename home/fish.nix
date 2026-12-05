{
  lib,
  hostname ? "",
  pkgs,
  pvectl,
  unstable,
  vpngate,
  ...
}:
let
  # Palette names map to different shades per terminal theme, so no single
  # segment style reads well in both; fish swaps configs on macOS appearance.
  starshipSettings = segment: separator: {
    add_newline = false;
    format = "$all$kubernetes$sudo$fill$cmd_duration$time$line_break$jobs$battery$status$container$netns$os$shell$character";
    fill.symbol = " ";
    cmd_duration.format = "[ $duration ](${segment})[│](${separator})";
    time = {
      disabled = false;
      time_format = "%I:%M:%S %p";
      format = "[ $time ](${segment})";
    };
    gcloud.disabled = true;
    nix_shell.disabled = true;
    kubernetes = {
      disabled = false;
      symbol = "☸ ";
      format = "[$symbol$context]($style) ";
      style = "bold blue";
    };
  };
in
{
  xdg.configFile = {
    "starship-light.toml".source = (pkgs.formats.toml { }).generate "starship-light.toml" (
      starshipSettings "fg:black bg:white" "fg:bright-black bg:white"
    );
    # Shadows fish's stock j.fish (an autojump/history completion), which runs
    # `complete -c j -e` and wipes the `j` alias's inherited `just` completions.
    "fish/completions/j.fish".text = "complete -c j -w just\n";
  }
  //
    lib.mapAttrs'
      (
        name: pkg:
        lib.nameValuePair "fish/completions/${name}.fish" {
          source = pkgs.runCommand "${name}-completions.fish" { } ''
            ${pkg}/bin/${name} completion fish > $out
          '';
        }
      )
      {
        inherit (unstable) kubectl;
        helm = unstable.kubernetes-helm;
        pvectl = pvectl.packages.${pkgs.stdenv.hostPlatform.system}.default;
        vpngate = vpngate.packages.${pkgs.stdenv.hostPlatform.system}.default.overrideAttrs (_: {
          vendorHash = "sha256-ywaF/VKjfCssuO5b4qYHIUWdbPlcIiaYX34+XpnMoUQ=";
        });
      };

  programs = {
    starship = {
      enable = true;
      enableFishIntegration = true;
      settings = starshipSettings "fg:black bg:bright-black" "fg:bright-white bg:bright-black";
    };

    fish = {
      enable = true;

      functions = {
        gh-clone = ''
          set dest (command gh-clone $argv | head -1)
          if test -n "$dest"
            cd $dest
          end
        '';
        s = ''
          set selected (fd --type d --exact-depth 3 --base-directory ~/src | fzf --exact)
          if test -n "$selected"
            cd ~/src/$selected
          end
        '';
        t = ''
          # Like s, but lands in a tmux session for the picked repo:
          # creates one rooted there if none exists, else hops into it.
          set selected (fd --type d --exact-depth 3 --base-directory ~/src | fzf --exact)
          test -n "$selected"; or return
          # basename also strips fd's trailing slash; tmux session names
          # can't contain "." or ":"
          set -l name (string replace -ra '[.:]' _ (basename $selected))
          if not tmux has-session -t "=$name" 2>/dev/null
            tmux new-session -d -s $name -c ~/src/$selected
          end
          if set -q TMUX
            tmux switch-client -t "=$name"
          else
            tmux attach-session -t "=$name"
          end
        '';
        ts = ''
          # Fuzzy-pick an existing tmux session and hop into it.
          set -l session (tmux ls -F '#S' 2>/dev/null | fzf --exact)
          test -n "$session"; or return
          if set -q TMUX
            tmux switch-client -t "=$session"
          else
            tmux attach-session -t "=$session"
          end
        '';
        # Browse live and past agent sessions: jump to a tab or resume (agora)
        cr = "agora $argv";
        # PR dashboard (gh-dash)
        prs = "gh-dash $argv";
        kdebug = "kubectl run debug-(random) --image=nicolaka/netshoot --restart=Never -it --rm -- bash";
        kdesc = ''
          set pod (kubectl get pods -o name | fzf)
          test -n "$pod"; and kubectl describe $pod
        '';
        kex = ''
          set pod (kubectl get pods -o name | fzf)
          test -n "$pod"; or return
          set containers (kubectl get $pod -o jsonpath='{.spec.containers[*].name}' | string split ' ')
          if test (count $containers) -gt 1
            set container (printf '%s\n' $containers | fzf)
            test -n "$container"; and kubectl exec -it $pod -c $container -- sh -c 'bash || sh'
          else
            kubectl exec -it $pod -- sh -c 'bash || sh'
          end
        '';
        klog = ''
          set pod (kubectl get pods -o name | fzf)
          test -n "$pod"; and kubectl logs -f $pod --all-containers
        '';
      };

      interactiveShellInit = ''
        set fish_greeting

        fish_vi_key_bindings
        bind -M insert \cw backward-kill-word
        bind -M insert \ce end-of-line
        bind -M insert \ca beginning-of-line

        set -x DOCKER_CLI_HINTS false
        set -x DOCKER_DEFAULT_PLATFORM linux/amd64
        set -x EDITOR vim
        # Outranks the model /model saves to settings.json
        set -x ANTHROPIC_MODEL ${if hostname == "kratos" then "claude-opus-5-5" else "claude-haiku-5-5"}
        set -x PAGER less
        ${lib.optionalString pkgs.stdenv.hostPlatform.isDarwin ''
          set secretive_sock $HOME/Library/Containers/com.maxgoedjen.Secretive.SecretAgent/Data/socket.ssh
          if test -S $secretive_sock
            set -x SSH_AUTH_SOCK $secretive_sock
          end
        ''}

        # Pick the starship config matching the terminal's own theme (fish asks
        # it via OSC 11). Unknown counts as dark: the macOS appearance is not
        # the terminal's theme, so it made the prompt white on dark terminals.
        # The terminal's reply arrives after the first prompt is drawn, so
        # repaint once the theme is known instead of waiting for a keypress.
        function __starship_appearance --on-variable fish_terminal_color_theme --on-event fish_prompt
          if test "$fish_terminal_color_theme" = light
            set -gx STARSHIP_CONFIG $HOME/.config/starship-light.toml
          else
            set -e STARSHIP_CONFIG
          end
          if status is-interactive; and not set -q __starship_repaint_done
            set -g __starship_repaint_done 1
            commandline -f repaint 2>/dev/null
          end
        end
        set -x TERM xterm-256color

        set -x PATH $PATH \
          ~/.cargo/bin \
          ~/.local/bin \
          ~/.npm-packages/bin \
          /opt/homebrew/bin \
          ~/.krew/bin \
          ~/bin

        # golang
        set -x GOPATH ~/go
        set -x GOBIN $GOPATH/bin
        set -x PATH $PATH $GOBIN

        test -f $HOME/.config/fish/work.fish && source $HOME/.config/fish/work.fish
        test -f $HOME/.config/fish/private.fish && source $HOME/.config/fish/private.fish
      '';

      shellInit = ''
        set -x GH_TELEMETRY false
        set -x DO_NOT_TRACK true
      '';

      shellAbbrs = lib.optionalAttrs (hostname == "kratos") {
        claude-rc = "env -u DO_NOT_TRACK claude rc";
      };

      shellAliases = {
        ".." = "cd ..";
        c = "claude";
        g = "git";
        gc = "git checkout $(git branch | fzf)";
        gco = "git checkout $(git branch -r | sed -e 's/^  origin\\///' | fzf)";
        gho = "gh repo view --json url --jq .url; gh repo view --web 2>/dev/null";
        ghp = "gh repo view --json url --jq '.url + \"/pulls\"'; gh pr list --web 2>/dev/null";
        gr = "cd $(git rev-parse --show-toplevel)";
        hd = "hunk diff";
        hdc = "hunk diff --cached";
        hl = "hunk log";
        hst = "hunk status";
        hs = "hunk show";
        j = "just";
        k = "kubecolor";
        kubectl = "kubecolor";
        kcx = "kubectx";
        kevents = "kubectl get events --sort-by=.lastTimestamp -A";
        kpf = "kubectl port-forward --address 0.0.0.0";
        ktree = "kubectl tree";
        kns = "kubens";
        l = "eza -la --git --group-directories-first";
        m = "make";
        pi-review = "pi --tools read,grep,find,ls -p";
        tf = "terraform";
        tree = "eza --tree";
        v = "nvim";
        zed = "zeditor";
      };
    };
  };
}
