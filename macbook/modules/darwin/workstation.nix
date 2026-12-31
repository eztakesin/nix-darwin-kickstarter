# Workstation desktop UX defaults, shell registration, keyboard/trackpad ergonomics, and CJK fonts.
{
  pkgs,
  my,
  ...
}: {
  programs.fish = {
    enable = true;
  };
  environment.shells = [pkgs.fish];

  system = {
    stateVersion = 6;

    defaults = {
      menuExtraClock.Show24Hour = true;

      dock = {
        autohide = true;
        show-recents = false;
      };

      finder = {
        _FXShowPosixPathInTitle = true;
        AppleShowAllExtensions = true;
        FXEnableExtensionChangeWarning = false;
        QuitMenuItem = true;
        ShowPathbar = true;
        ShowStatusBar = true;
      };

      trackpad = {
        TrackpadRightClick = true;
        TrackpadThreeFingerDrag = true;
      };

      NSGlobalDomain = {
        AppleKeyboardUIMode = 3;
        ApplePressAndHoldEnabled = true;
        InitialKeyRepeat = 15;
        KeyRepeat = 3;
        NSAutomaticCapitalizationEnabled = false;
        NSAutomaticDashSubstitutionEnabled = false;
        NSAutomaticPeriodSubstitutionEnabled = false;
        NSAutomaticQuoteSubstitutionEnabled = false;
        NSAutomaticSpellingCorrectionEnabled = false;
        NSNavPanelExpandedStateForSaveMode = true;
        NSNavPanelExpandedStateForSaveMode2 = true;
        "com.apple.sound.beep.feedback" = 0;
        "com.apple.swipescrolldirection" = true;
      };

      CustomUserPreferences.".GlobalPreferences" = {
        AppleSpacesSwitchOnActivate = true;
      };
      CustomUserPreferences.NSGlobalDomain = {
        WebKitDeveloperExtras = true;
      };
      CustomUserPreferences."com.apple.finder".ShowExternalHardDrivesOnDesktop = true;
      CustomUserPreferences."com.apple.finder"._FXSortFoldersFirst = true;
      CustomUserPreferences."com.apple.finder".FXDefaultSearchScope = "SCcf";
      CustomUserPreferences."com.apple.desktopservices".DSDontWriteNetworkStores = true;
      CustomUserPreferences."com.apple.desktopservices".DSDontWriteUSBStores = true;
      CustomUserPreferences."com.apple.spaces".spans-displays = 0;
      CustomUserPreferences."com.apple.WindowManager".EnableStandardClickToShowDesktop = 0;
      CustomUserPreferences."com.apple.WindowManager".HideDesktop = 1;
      CustomUserPreferences."com.apple.WindowManager".StageManagerHideWidgets = 1;
      CustomUserPreferences."com.apple.WindowManager".StandardHideDesktopIcons = 1;
      CustomUserPreferences."com.apple.WindowManager".StandardHideWidgets = 1;
      CustomUserPreferences."com.apple.screencapture".location = "~/Pictures";
      CustomUserPreferences."com.apple.screencapture".type = "png";
    };

    keyboard = {
      enableKeyMapping = true;
      swapLeftCommandAndLeftAlt = false;
    };
  };

  fonts.packages =
    builtins.map (attrPath: pkgs.lib.getAttrFromPath attrPath pkgs) [
      ["material-design-icons"]
      ["nerd-fonts" "fira-code"]
      ["nerd-fonts" "symbols-only"]
      ["nerd-fonts" "jetbrains-mono"]
      # nerd-fonts.iosevka / iosevka-term / SGr-IosevkaFixed removed
      # 2026-07: unreferenced by any config, and their 216 faces pushed the
      # font count past what MS Office can enumerate (its "unable to load
      # all your fonts" limit).
      ["nerd-fonts" "dejavu-sans-mono"] # was cask: font-dejavu-sans-mono-nerd-font

      # CJK & general fonts (migrated from Homebrew casks)
      ["dejavu_fonts"]
      ["noto-fonts-color-emoji"]
      # Free substitutes for Windows Japanese fonts (ＭＳ (Ｐ)ゴシック /
      # ＭＳ 明朝) in non-Office apps. Note MS Office doesn't need these:
      # it bundles the real MS fonts privately in its DFonts folder.
      # BIZ UD(P)Gothic is Morisawa's MS-Office-tuned Gothic substitute;
      # IPAex covers Mincho (BIZ UD Mincho is not in nixpkgs).
      ["biz-ud-gothic"]
      ["ipaexfont"]
      ["font-awesome"]
      ["hanazono"]
      # Roman for PDF.
      ["liberation_ttf"]
      ["fira-code"]
      ["fira-code-symbols"]
      # source-han-{sans,serif,mono} intentionally omitted: nixpkgs ships
      # them as CFF super-OTCs (SourceHanSans.ttc etc.), which MS Office
      # cannot parse (same issue as the variable Noto CJK OTCs below), and
      # their glyphs are identical to the Noto CJK static packages — Source
      # Han and Noto CJK are the same typefaces under different family names.
      ["source-han-code-jp"]
      ["wqy_microhei"]
      ["wqy_zenhei"]
      ["arphic-ukai"]
      ["arphic-uming"]
      ["unfonts-core"]
    ]
    ++ [
      # noto-fonts (the global-scripts pack) removed 2026-07: unreferenced,
      # 229 files incl. 93 variable fonts Office handles poorly; macOS
      # system fonts cover common scripts, Noto CJK below covers CJK.
      # NOT noto-fonts-cjk-{sans,serif}(-static): all nixpkgs variants ship
      # CFF collections (.ttc/OTC), which MS Office cannot parse — see the
      # comment in pkgs/noto-cjk-otf.nix. This custom package provides the
      # same "Noto Sans/Serif CJK JP/SC" families as single OTFs instead.
      my.pkgs.noto-cjk-otf
      # Only the Mono SC family (what Firefox references) — the full
      # sarasa-gothic ships 480 faces; see pkgs/sarasa-mono-sc.nix.
      my.pkgs.sarasa-mono-sc
    ];
}
