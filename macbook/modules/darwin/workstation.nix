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
        "NSNavPanelExpandedStateForSaveMode2" = true;
        "com.apple.sound.beep.feedback" = 0;
        "com.apple.swipescrolldirection" = true;
      };

      CustomUserPreferences.".GlobalPreferences" = {
        "AppleSpacesSwitchOnActivate" = true;
      };
      CustomUserPreferences.NSGlobalDomain = {
        "WebKitDeveloperExtras" = true;
      };
      CustomUserPreferences."com.apple.finder".ShowExternalHardDrivesOnDesktop = true;
      CustomUserPreferences."com.apple.finder"._FXSortFoldersFirst = true;
      CustomUserPreferences."com.apple.finder".FXDefaultSearchScope = "SCcf";
      CustomUserPreferences."com.apple.desktopservices".DSDontWriteNetworkStores = true;
      CustomUserPreferences."com.apple.desktopservices".DSDontWriteUSBStores = true;
      CustomUserPreferences."com.apple.spaces"."spans-displays" = 0;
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
      "swapLeftCommandAndLeftAlt" = false;
    };
  };

  fonts.packages =
    builtins.map (attrPath: pkgs.lib.getAttrFromPath attrPath pkgs) [
      ["material-design-icons"]
      ["nerd-fonts" "fira-code"]
      ["nerd-fonts" "symbols-only"]
      ["nerd-fonts" "jetbrains-mono"]
      ["nerd-fonts" "dejavu-sans-mono"]
      ["dejavu_fonts"]
      ["noto-fonts-color-emoji"]
      ["biz-ud-gothic"]
      ["ipaexfont"]
      ["font-awesome"]
      ["hanazono"]
      ["liberation_ttf"]
      ["fira-code"]
      ["fira-code-symbols"]
      ["source-han-code-jp"]
      ["wqy_microhei"]
      ["wqy_zenhei"]
      ["arphic-ukai"]
      ["arphic-uming"]
      ["unfonts-core"]
    ]
    ++ [
      my.pkgs.noto-cjk-otf
      my.pkgs.sarasa-mono-sc
    ];
}
