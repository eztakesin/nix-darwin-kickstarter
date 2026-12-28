# Host identity, primary operator account, perimeter firewall, macOS privacy defaults,
# on-demand TCC reset command, and LaunchAgent npm hardening environment.
{
  config,
  lib,
  pkgs,
  hostname,
  username,
  my,
  ...
}: {
  networking = {
    hostName = hostname;
    computerName = hostname;
    applicationFirewall = {
      enable = true;
      blockAllIncoming = true;
      enableStealthMode = true;
      allowSigned = false;
      allowSignedApp = false;
    };
  };

  system = {
    primaryUser = username;
    activationScripts.postActivation.text = lib.mkAfter ''
      /usr/bin/defaults write "/Library/Application Support/CrashReporter/DiagnosticMessagesHistory" AutoSubmit -bool false
      /usr/bin/defaults write "/Library/Application Support/CrashReporter/DiagnosticMessagesHistory" ThirdPartyDataSubmit -bool false
    '';
    defaults = {
      loginwindow = {
        GuestEnabled = false;
        SHOWFULLNAME = true;
      };
      CustomUserPreferences."com.apple.AdLib" = {
        "allowApplePersonalizedAdvertising" = false;
        allowIdentifierForAdvertising = false;
      };
      CustomUserPreferences."com.apple.assistant.support" = {
        "Siri Data Sharing Opt-In Status" = 2;
      };
      CustomUserPreferences."com.apple.ImageCapture" = {
        disableHotPlug = true;
      };
      CustomUserPreferences."com.apple.LaunchServices".LSQuarantine = true;
      CustomUserPreferences."com.apple.screensaver" = {
        askForPassword = 1;
        askForPasswordDelay = 0;
      };
    };
  };

  users.users.${username} = {
    "home" = "/Users/${username}";
    description = my.user.fullName or username;
  };

  time.timeZone = my.user.timeZone or "UTC";

  security.pam.services.sudo_local."touchIdAuth" = true;

  # Export npm/pnpm supply-chain protections to Finder/Dock/GUI child processes via launchd.
  launchd.user.agents.npm-hardening-env = {
    serviceConfig = {
      Label = "org.nix-darwin.npm-hardening-env";
      ProgramArguments = [
        "/bin/sh"
        "-c"
        "/bin/launchctl setenv NPM_CONFIG_IGNORE_SCRIPTS true; /bin/launchctl setenv NPM_CONFIG_MIN_RELEASE_AGE 7; /bin/launchctl setenv NPM_CONFIG_AUDIT true; /bin/launchctl setenv PNPM_CONFIG_IGNORE_SCRIPTS true"
      ];
      RunAtLoad = true;
    };
  };

  # On-demand Privacy/TCC cleanup utility (does not execute automatically during activation
  # so active calls, backups, and Downloads remain uninterrupted).
  environment.systemPackages = [
    (pkgs.writeShellScriptBin "tcc-reset-all" ''
      set -u
      owner=${lib.escapeShellArg config.system.primaryUser}
      target="''${SUDO_USER:-$owner}"
      errs=0

      clear_perm() {
        local kind="$1"
        local svc="$2"
        shift 2
        local res code
        res=$("$@" /usr/bin/tccutil reset "$svc" 2>&1)
        code=$?
        if [ "$code" -eq 0 ]; then
          printf '[ok]   %-6s %s\n' "$kind" "$svc"
        else
          printf '[FAIL] %-6s %s (exit %d): %s\n' "$kind" "$svc" "$code" "$res" >&2
          errs=$((errs + 1))
        fi
      }

      local_services=(
        SystemPolicyDesktopFolder
        SystemPolicyDocumentsFolder
        SystemPolicyDownloadsFolder
        SystemPolicyNetworkVolumes
        SystemPolicyRemovableVolumes
        AppleEvents
        Calendar
        AddressBook
        Willow
        MediaLibrary
        WebBrowserPublicKeyCredential
        Reminders
        BluetoothAlways
        Camera
        Microphone
        Motion
        SpeechRecognition
      )

      admin_services=(
        Accessibility
        AccessibilityPerTarget
        DeveloperTool
        SystemPolicyAllFiles
        ListenEvent
        ListenEventPerTarget
        RemoteDesktop
        ScreenCapture
        AudioCapture
        SystemPolicySysAdminFiles
      )

      if [ "$(/usr/bin/id -u)" -eq 0 ]; then
        uid="$(/usr/bin/id -u -- "$target")"
        echo "Resetting user TCC permissions for $target ($uid)..."
        for svc in "''${local_services[@]}"; do
          clear_perm user "$svc" \
            /bin/launchctl asuser "$uid" /usr/bin/sudo --user="$target" --set-home --
        done
        echo "Resetting system TCC permissions..."
        for svc in "''${admin_services[@]}"; do
          clear_perm system "$svc"
        done
      else
        echo "Resetting user TCC permissions for $(/usr/bin/id -un)..."
        for svc in "''${local_services[@]}"; do
          clear_perm user "$svc"
        done
        echo "Note: run with sudo to include Accessibility / ScreenCapture / FDA scopes." >&2
      fi

      if [ "$errs" -gt 0 ]; then
        echo "tcc-reset-all reported $errs failure(s)." >&2
        exit 1
      fi
    '')
  ];
}
