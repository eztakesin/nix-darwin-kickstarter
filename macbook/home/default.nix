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
    ]
    # Machine-local trading daemons stay behind `skip-worktree` and are only imported when
    # explicitly opted in via git-ignored `macbook/my/private.nix` (`features.enableTrading = true`).
    ++ lib.optional (builtins.pathExists ./trading.nix && ((my.features or {}).enableTrading or false)) ./trading.nix;

  home = {
    username = my.user.username;
    homeDirectory = "/Users/${my.user.username}";

    file = {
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
