{lib, ...}: let
  shellSync = import ./lib-shell-sync.nix;
  iconMap = lib.mapAttrs (_: glyph: {symbol = glyph;});

  langIcons = iconMap {
    aws = "  ";
    buf = " ";
    c = " ";
    conda = " ";
    crystal = " ";
    dart = " ";
    docker_context = " ";
    elixir = " ";
    elm = " ";
    fennel = " ";
    fossil_branch = " ";
    golang = " ";
    guix_shell = " ";
    haskell = " ";
    haxe = " ";
    hg_branch = " ";
    java = " ";
    julia = " ";
    kotlin = " ";
    lua = " ";
    memory_usage = "󰍛 ";
    meson = "󰔷 ";
    nim = "󰆥 ";
    nodejs = " ";
    ocaml = " ";
    package = "󰏗 ";
    perl = " ";
    php = " ";
    pijul_channel = " ";
    python = " ";
    rlang = "󰟔 ";
    ruby = " ";
    rust = "󱘗 ";
    scala = " ";
    swift = " ";
    zig = " ";
  };
in {
  programs = {
    starship = {
      enable = true;
      inherit (shellSync) enableBashIntegration enableFishIntegration enableZshIntegration;

      settings =
        {
          "add_newline" = false;
          scan_timeout = 10;
          "command_timeout" = 1000;
          format = lib.concatStrings [
            "$directory"
            "$git_branch"
            "$git_commit"
            "$git_status"
            "$cmd_duration"
            "$line_break"
            "$python"
            "$character"
          ];

          character = let
            modeArrow = color: "[<](${color})";
          in {
            "success_symbol" = "[>](white)";
            "error_symbol" = "[>](red)";
            "vicmd_symbol" = modeArrow "green";
            "vimcmd_replace_one_symbol" = modeArrow "bold purple";
            "vimcmd_replace_symbol" = modeArrow "bold purple";
            "vimcmd_visual_symbol" = modeArrow "bold yellow";
          };

          cmd_duration = {
            format = "[" + "$duration]($style)";
            style = "yellow";
          };

          directory = {
            read_only = " 󰌾";
            "truncation_length" = 5;
            format = "[" + "$path]($style) ";
            style = "blue";
          };

          git_branch = {
            symbol = " ";
            format = "[" + "$branch]($style) ";
            style = "#f1c4cd";
          };

          git_commit = {
            format = "[" + "$hash]($style) ";
            style = "#c8adc4";
            "only_detached" = false;
            "tag_disabled" = true;
          };

          git_state = {
            format = "([" + "$state( $progress_current/$progress_total)]($style)) ";
            style = "bright-" + "black";
          };

          git_status = {
            format = builtins.concatStringsSep "" [
              "[[(*$conflicted$untracked$modified$staged$renamed$deleted)](218)"
              " ($ahead_behind$stashed)]($style) "
            ];
            style = "cyan";
            conflicted = "​";
            untracked = "​";
            modified = "​";
            staged = "​";
            renamed = "​";
            deleted = "​";
            stashed = "≡";
          };

          nix_shell = {
            symbol = " ";
            format = "[" + "$symbol$state( ($name))]($style) ";
          };

          time = {
            disabled = false;
            format = "$time" + "($style) ";
            time_format = "%T";
            style = "bold " + "yellow";
            "utc_time_offset" = "-5";
          };

          hostname = {
            ssh_symbol = " ";
          };

          os.symbols =
            {
              Alpaquita = " ";
              Alpine = " ";
              AlmaLinux = " ";
              Amazon = " ";
              Android = " ";
              Arch = " ";
              Artix = " ";
              CentOS = " ";
              Debian = " ";
              DragonFly = " ";
              Emscripten = " ";
              EndeavourOS = " ";
              Fedora = " ";
              FreeBSD = " ";
              Garuda = "󰛓 ";
              Gentoo = " ";
              HardenedBSD = "󰞌 ";
              Illumos = "󰈸 ";
              Kali = " ";
              Linux = " ";
              Mabox = " ";
              Macos = " ";
              Manjaro = " ";
              Mariner = " ";
              MidnightBSD = " ";
              Mint = " ";
              NetBSD = " ";
              NixOS = " ";
              OpenBSD = "󰈺 ";
              openSUSE = " ";
              OracleLinux = "󰌷 ";
              Pop = " ";
              Raspbian = " ";
              Redhat = " ";
              RockyLinux = " ";
              Redox = "󰀘 ";
              Solus = "󰠳 ";
              SUSE = " ";
              Ubuntu = " ";
              Unknown = " ";
              Void = " ";
              Windows = "󰍲 ";
            }
            // {"RedHatEnterprise" = " ";};
        }
        // langIcons;
    };
  };
}
