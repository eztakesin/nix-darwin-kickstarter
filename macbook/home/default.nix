{
  pkgs,
  config,
  lib,
  my,
  ...
}: {
  imports =
    [
      ./core.nix
      ./git.nix
      ./gpg.nix
      ./starship.nix
      ./fish.nix
      ./kitty.nix
      ./ssh.nix
      ./aria2.nix
      ./agent-skills.nix
      ./bash.nix
      ./bat.nix
      ./btop.nix
      ./devops.nix
      ./eza.nix
      ./fd.nix
      ./firefox.nix
      ./gh.nix
      ./htop.nix
      ./hyfetch.nix
      ./joshuto.nix
      ./jq.nix
      ./lazygit.nix
      ./less.nix
      ./neovim.nix
      ./ranger.nix
      ./ripgrep.nix
      ./rust.nix
      ./skim.nix
      ./sops.nix
      ./tealdeer.nix
      ./yazi.nix
      ./yt-dlp.nix
      ./zellij.nix
      ./zoxide.nix
      # emacs: intentionally not enabled — see overlays/emacs.nix and the
      # emacs-config flake input. (was: programs.emacs.package = pkgs.emacs-overlays)
    ]
    # trading.nix: the repo carries only a do-nothing stub; the real
    # machine-local content lives in the working tree behind
    # `git update-index --skip-worktree`. Flake dirty-builds copy the
    # WORKING-TREE content of tracked files, so local builds get the real
    # module while clones only ever see (and import) the empty stub.
    # Machine-local trading daemons stay behind `skip-worktree` and are only imported when
    # explicitly opted in via git-ignored `macbook/my/private.nix` (`features.enableTrading = true`).
    ++ lib.optional (builtins.pathExists ./trading.nix && ((my.features or {}).enableTrading or false)) ./trading.nix;

  home = {
    username = my.user.username;
    homeDirectory = "/Users/${my.user.username}";

    file = {
      # aria2 config itself is managed by programs.aria2 (home/aria2.nix,
      # written to ~/.config/aria2/aria2.conf). Only the tracker updater
      # lives in ~/.aria2/ next to aria2's state files; it refreshes the
      # bt-tracker list of the running daemon via RPC.
      ".aria2/trackers-list-aria2.sh" = {
        source = ../dotfiles/aria2/trackers-list-aria2.sh;
        executable = true;
      };
      "Pictures/wallpaper.png" = {
        source = ../dotfiles/wallpapers/wallpaper.png;
      };
      "Library/Application Support/Code/User/mcp.json".text = builtins.toJSON {
        servers.stripe = {
          type = "http";
          url = "https://mcp.stripe.com";
        };
      };
    };

    stateVersion = "26.05";
  };

  programs.home-manager = {
    enable = true;
  };
}
