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
    # NOTE: smb.NetBIOSName is removed because macOS SIP blocks writes to
    # /Library/Preferences/SystemConfiguration/com.apple.smb.server
    # Set NetBIOS name manually via: System Settings > General > Sharing

    # Declarative macOS Application Firewall (ALF).
    # Re-enforced on every `darwin-rebuild switch`, preventing social-engineering
    # "toggle firewall off" drift from persisting across rebuilds.
    # Loopback traffic (e.g. aria2 RPC, local proxies) is unaffected.
    applicationFirewall = {
      enable = true;
      blockAllIncoming = true;
      enableStealthMode = true;
      # Defense-in-depth if blockAllIncoming is ever toggled off temporarily.
      allowSigned = false;
      allowSignedApp = false;
    };
  };

  system = {
    primaryUser = username;
    # Disable macOS Analytics & CrashReporter submission to Apple and app developers
    # (matches Privacy & Security -> Analytics & Improvements -> Share Mac Analytics /
    # Share with app developers = OFF).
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
        allowApplePersonalizedAdvertising = false;
        allowIdentifierForAdvertising = false;
      };
      CustomUserPreferences."com.apple.assistant.support" = {
        # 2 = Opted Out ("Improve Siri & Dictation" = OFF)
        "Siri Data Sharing Opt-In Status" = 2;
      };
      CustomUserPreferences."com.apple.ImageCapture" = {
        disableHotPlug = true;
      };
      # Always enforce Gatekeeper quarantine prompts for downloaded files
      CustomUserPreferences."com.apple.LaunchServices".LSQuarantine = true;
      CustomUserPreferences."com.apple.screensaver" = {
        askForPassword = 1;
        askForPasswordDelay = 0;
      };
    };
  };

  # Deliberately do NOT add `username` to `nix.settings.trusted-users`:
  # trusted-users is root-equivalent via nix-daemon (see modules/darwin/daemon.nix).
  users.users.${username} = {
    home = "/Users/${username}";
    description = my.user.fullName or username;
  };

  time.timeZone = my.user.timeZone or "UTC";

  security.pam.services.sudo_local.touchIdAuth = true;

  # Export npm/pnpm supply-chain protections to Finder/Dock/GUI child processes via launchd.
  # Layer 1 GUI environment enforcement: macOS GUI apps launched via Finder/Dock/
  # Spotlight do not read fish `home.sessionVariables`. Exporting `NPM_CONFIG_*`
  # into the user's launchd environment ensures GUI/IDE subprocesses inherit
  # `NPM_CONFIG_IGNORE_SCRIPTS=true`, which overrides any malicious project `.npmrc`
  # (npm precedence: CLI flags > ENV vars > project .npmrc > user ~/.npmrc).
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

  # On-demand TCC privacy reset command (`tcc-reset-all`).
  #
  # Deliberately NOT executed inside `system.activationScripts.postActivation`:
  # wiping TCC grants on every `darwin-rebuild switch` interrupts active call
  # cameras/screen sharing, keyboard utilities, and background downloads (e.g.
  # aria2 writing to Downloads), and induces click-through "Allow" fatigue.
  #
  # IMPORTANT LIMITATION: resetting TCC only clears existing grants; once you
  # re-approve an IDE or terminal, child processes it spawns inherit that grant.
  # The primary boundary is NEVER granting Desktop, Documents, Downloads, or
  # Full Disk Access to IDEs or terminals in the first place.
  #
  # Verified against macOS 27 `tccd` service names (`kTCCService*`).
  # Deliberately EXCLUDED:
  # - `SystemPolicyAppBundles` (App Management): omitted per user preference.
  # - `Photos` / `PhotosAdd` (Bluesky Limited Access) & `FocusStatus` (Messages):
  #   macOS SIP prevents scripts from re-granting specific apps; reset manually
  #   only if you intend to wipe Bluesky/Messages too.
  # - Local Network: managed by `nehelper` under SIP, not `tccutil`.
  #
  # Usage:
  #   tcc-reset-all        -> resets the 17 user-scoped TCC services
  #   sudo tcc-reset-all   -> resets all 17 user-scoped + 10 system-scoped services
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
