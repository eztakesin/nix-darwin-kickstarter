{
  config,
  lib,
  pkgs,
  my,
  ...
}:
###################################################################################
#
#  macOS's System configuration
#
#  All the configuration options are documented here:
#    https://nix-darwin.github.io/nix-darwin/manual/index.html#sec-options
#  Incomplete list of macOS `defaults` commands :
#    https://github.com/yannbertrand/macos-defaults
#
###################################################################################
let
  verifyIdeIntegrity = pkgs.writeShellScriptBin "verify-ide-integrity" ''
    set -u
    FIND=${pkgs.findutils}/bin/find
    GREP=${pkgs.gnugrep}/bin/grep
    JQ=${pkgs.jq}/bin/jq
    RSYNC=${pkgs.rsync}/bin/rsync
    failures=0

    nix_apps_dir="''${VERIFY_NIX_APPS_DIR:-/Applications/Nix Apps}"
    sys_apps_dir="''${VERIFY_SYSTEM_APPS_DIR:-/run/current-system/Applications}"

    verify_notarized_app() {
      local app="$1"
      local team="$2"
      local req="=anchor apple generic and certificate leaf[subject.OU] = \"$team\""
      if ! /usr/bin/codesign --verify --deep --strict -R "$req" "$app" >/dev/null 2>&1; then
        echo "[FAIL] codesign Team ID ($team) verification failed: $app" >&2
        failures=$((failures + 1))
      else
        echo "[OK]   codesign + Team ID ($team) valid: $app"
      fi
      if ! /usr/sbin/spctl --assess --type execute "$app" >/dev/null 2>&1; then
        echo "[FAIL] spctl Gatekeeper assessment failed: $app" >&2
        failures=$((failures + 1))
      else
        echo "[OK]   spctl accepted: $app"
      fi
    }

    verify_store_parity() {
      local name="$1"
      local deployed="$nix_apps_dir/$name"
      local store_orig="$sys_apps_dir/$name"
      if [ ! -e "$store_orig" ]; then
        echo "[WARN] store original not found for parity check: $store_orig" >&2
        return
      fi
      local diff_out
      # nix-darwin's activate script runs `ensureAppManagement()` which touches a
      # 0-byte root-owned `.DS_Store` at each bundle root to probe macOS TCC.
      # Exclude ONLY the bundle-root `/.DS_Store` from rsync parity and assert
      # below that any present root `.DS_Store` is a 0-byte root-owned regular file.
      if [ -e "$deployed/.DS_Store" ] || [ -L "$deployed/.DS_Store" ]; then
        local ds_uid
        ds_uid="$(/usr/bin/stat -f '%u' "$deployed/.DS_Store" 2>/dev/null || echo 99999)"
        if [ -L "$deployed/.DS_Store" ] || [ ! -f "$deployed/.DS_Store" ] || [ -s "$deployed/.DS_Store" ] || [ "$ds_uid" -ne 0 ]; then
          echo "[FAIL] unexpected non-empty or non-root .DS_Store in $deployed" >&2
          failures=$((failures + 1))
        fi
      fi
      diff_out="$("$RSYNC" --dry-run --itemize-changes --checksum --copy-unsafe-links --archive --delete --no-perms --no-owner --no-group --no-times --exclude='/.DS_Store' "$store_orig/" "$deployed/" 2>&1)"
      local rc=$?
      if [ "$rc" -ne 0 ] || [ -n "$diff_out" ]; then
        echo "[FAIL] store checksum parity mismatch for $deployed vs $store_orig" >&2
        printf '%s\n' "$diff_out" | head -20 >&2
        failures=$((failures + 1))
      else
        echo "[OK]   store byte-for-byte parity verified: $name"
      fi
    }

    echo "=== [1] Root-owned read-only Nix GUI bundles ($nix_apps_dir) ==="
    if [ -d "$nix_apps_dir" ]; then
      dir_uid="$(/usr/bin/stat -f '%u' "$nix_apps_dir")"
      if [ "$dir_uid" -ne 0 ]; then
        echo "[FAIL] $nix_apps_dir is owned by uid $dir_uid (expected root uid 0; possible folder swap!)" >&2
        failures=$((failures + 1))
      else
        echo "[OK]   $nix_apps_dir directory owned by root (uid 0)"
      fi
    else
      echo "[FAIL] $nix_apps_dir directory missing" >&2
      failures=$((failures + 1))
    fi

    checked_nix_apps=0
    if [ -d "$sys_apps_dir" ]; then
      for orig in "$sys_apps_dir"/*.app; do
        [ -e "$orig" ] || continue
        name="$(basename "$orig")"
        app="$nix_apps_dir/$name"
        checked_nix_apps=$((checked_nix_apps + 1))
        if [ ! -e "$app" ]; then
          echo "[MISS] $app (run darwin-rebuild switch to deploy)" >&2
          failures=$((failures + 1))
          continue
        fi
        owner_uid="$(/usr/bin/stat -f '%u' "$app")"
        if [ "$owner_uid" -ne 0 ]; then
          echo "[FAIL] $app is owned by uid $owner_uid (expected root uid 0)" >&2
          failures=$((failures + 1))
        elif [ -w "$app" ] && [ "$(/usr/bin/id -u)" -ne 0 ]; then
          echo "[FAIL] $app is writable by current user" >&2
          failures=$((failures + 1))
        else
          echo "[OK]   $app (owner uid $owner_uid, non-writable)"
        fi
        # Byte-for-byte checksum comparison against immutable /nix/store original.
        # Handles nixpkgs ad-hoc repacks (e.g. Proton Mail.app, OpenCode.app)
        # without codesign/spctl false failures while also catching any tampering.
        verify_store_parity "$name"
        # Extra notarized Apple Team ID + Gatekeeper check for signed IDE bundles.
        case "$name" in
          "Visual Studio Code.app") verify_notarized_app "$app" "UBF8T346G9" ;;
          "Cursor.app") verify_notarized_app "$app" "VDXQ22DGB9" ;;
        esac
      done
    fi
    if [ "$checked_nix_apps" -eq 0 ]; then
      echo "[INFO] No .app bundles in $sys_apps_dir yet (pre-switch generation)"
    elif [ -d "$nix_apps_dir" ]; then
      for deployed in "$nix_apps_dir"/*.app; do
        [ -e "$deployed" ] || continue
        name="$(basename "$deployed")"
        if [ ! -e "$sys_apps_dir/$name" ]; then
          echo "[FAIL] unexpected non-store app in $nix_apps_dir: $deployed" >&2
          failures=$((failures + 1))
        fi
      done
    fi

    hm_apps="$HOME/Applications/Home Manager Apps"
    if [ -d "$hm_apps" ]; then
      stale_hm="$("$FIND" "$hm_apps" -maxdepth 1 -name '*.app' -print 2>/dev/null || true)"
      if [ -n "$stale_hm" ]; then
        echo "[WARN] Stale user-writable .app bundles remain in $hm_apps (remove after switch):" >&2
        printf '%s\n' "$stale_hm" | sed 's/^/       /' >&2
      else
        echo "[OK]   $hm_apps has zero user-writable .app bundles"
      fi
    fi

    echo "=== [2] User-managed / Homebrew GUI Electron bundles (/Applications) ==="
    for entry in \
      "/Applications/Antigravity.app|EQHXZ8M8AV" \
      "/Applications/Claude.app|Q6L2SF6YDW" \
      "/Applications/Discord Canary.app|53Q6R32WPB"; do
      app="''${entry%%|*}"
      team="''${entry##*|}"
      [ -e "$app" ] || continue
      verify_notarized_app "$app" "$team"
    done

    echo "=== [3] Scan @vscode/deviceid for CCCS TA25-0064 / Blockvora IoCs ==="
    sig='\bss_inz\b|\bss_eval\b|\bss_upf\b|\bss_upd\b|recursiveHttpUpload|verify-human/5-74|process\.env\.jsbot|BCGZ1\||AppleAccountSync|eslint-runner\.js|vs_cache|02e4f3e7-9442-4f9c-a6f4-4fa136605d1c|138\.226\.247\.154'
    for root in \
      "$nix_apps_dir/Visual Studio Code.app" \
      "$nix_apps_dir/Cursor.app" \
      "/Applications/Antigravity.app"; do
      [ -d "$root" ] || continue
      while IFS= read -r f; do
        if "$GREP" -qE "$sig" "$f" 2>/dev/null; then
          echo "[ALERT] Suspicious signature in $f" >&2
          failures=$((failures + 1))
        fi
      done < <("$FIND" "$root" -path '*deviceid*' -name '*.js' -type f 2>/dev/null)
    done

    echo "=== [4] Audit writable auto-exec AI / MCP / hooks / plugins / skills / _npx (no secrets printed) ==="
    for cfg in \
      "$HOME/.cursor/mcp.json" \
      "$HOME/.cursor/argv.json" \
      "$HOME/.vscode/argv.json" \
      "$HOME/.gemini/settings.json" \
      "$HOME/.gemini/antigravity/mcp_config.json" \
      "$HOME/.claude/settings.json" \
      "$HOME/.claude/settings.local.json" \
      "$HOME/.claude.json"; do
      [ -f "$cfg" ] || continue
      if "$GREP" -qE "$sig" "$cfg" 2>/dev/null; then
        echo "[ALERT] Suspicious signature in $cfg" >&2
        failures=$((failures + 1))
      else
        echo "[OK]   clean IoC check: $cfg"
      fi
      # Print MCP command + args, per-project ~/.claude.json mcpServers, and hook commands (never env/secrets).
      "$JQ" -r '
        def fmt_srv:
          (.command // .url // "unknown")
          + (if (.args | type) == "array" and (.args | length) > 0 then " " + (.args | map(tostring) | join(" ")) else "" end);
        (if (.mcpServers | type) == "object" then
          .mcpServers | to_entries[] | "       mcpServer: \(.key) -> \(.value | fmt_srv)"
        else empty end),
        (if (.projects | type) == "object" then
          .projects | to_entries[] | .key as $proj |
          (.value.mcpServers // {}) | if type == "object" then
            to_entries[] | "       projectMcp[\($proj)]: \(.key) -> \(.value | fmt_srv)"
          else empty end
        else empty end),
        (if (.hooks | type) == "object" then
          .hooks | to_entries[] | .key as $ev |
          (.value | if type == "array" then .[] else . end) |
          if (type == "object" and (.hooks | type) == "array") then
            .matcher as $m | .hooks[] | "       hook[\($ev)\(if $m then ":" + ($m|tostring) else "" end)]: \(.type // "cmd") -> \(.command // "n/a")"
          elif type == "object" then
            "       hook[\($ev)]: \(.type // "cmd") -> \(.command // "n/a")"
          else
            "       hook[\($ev)]: \(tostring)"
          end
        else empty end)
      ' "$cfg" 2>/dev/null || true
    done

    for autodir in \
      "$HOME/.vscode/extensions" \
      "$HOME/.cursor/extensions" \
      "$HOME/.antigravity-ide/extensions" \
      "$HOME/.claude/plugins" \
      "$HOME/.claude/skills" \
      "$HOME/.config/opencode" \
      "$HOME/.copilot/installed-plugins" \
      "$HOME/.gemini/config/plugins" \
      "$HOME/.gemini/antigravity" \
      "$HOME/.npm/_npx"; do
      [ -e "$autodir" ] || continue
      if [ "$autodir" = "$HOME/.npm/_npx" ] && [ -d "$autodir" ]; then
        echo "[INFO] Active ~/.npm/_npx cached packages:"
        for d in "$autodir"/*; do
          [ -d "$d" ] || continue
          pkgs_list="$("$JQ" -r '(.dependencies // {}) | to_entries | map("\(.key)@\(.value)") | join(", ")' "$d/package.json" 2>/dev/null || echo "unknown")"
          echo "       $(basename "$d"): $pkgs_list"
        done
      fi
      # Exclude noisy Antigravity brain/conversation artifacts from IoC/mtime sweeps.
      if [ "$autodir" = "$HOME/.gemini/antigravity" ]; then
        hits="$("$FIND" "$autodir" -maxdepth 3 \( -name brain -o -name conversations -o -name implicit -o -name code_tracker -o -name annotations -o -name browser_recordings \) -prune -o -type f -size -2M -exec "$GREP" -IlE "$sig" {} + 2>/dev/null | head -10 || true)"
        recent="$("$FIND" "$autodir" -maxdepth 3 \( -name brain -o -name conversations -o -name implicit -o -name code_tracker -o -name annotations -o -name browser_recordings \) -prune -o -type f -mtime -7 ! -name '*.pb' ! -name '*.log' ! -name '*.sqlite*' ! -name '*.db*' -print 2>/dev/null | head -15 || true)"
      else
        hits="$("$GREP" -rIlE "$sig" "$autodir" 2>/dev/null | head -10 || true)"
        recent="$("$FIND" "$autodir" -maxdepth 4 -type f -mtime -7 ! -name '*.log' ! -name '*.sqlite*' ! -name '*.db*' -print 2>/dev/null | head -15 || true)"
      fi
      if [ -n "$hits" ]; then
        echo "[ALERT] Suspicious signature found under $autodir:" >&2
        printf '%s\n' "$hits" | sed 's/^/       /' >&2
        failures=$((failures + 1))
      else
        echo "[OK]   no CCCS/Blockvora signatures in $autodir"
      fi
      if [ -n "$recent" ]; then
        echo "[INFO] Files modified in last 7d under $autodir:"
        printf '%s\n' "$recent" | sed 's/^/       /'
      fi
    done

    if [ "$failures" -gt 0 ]; then
      echo "verify-ide-integrity detected $failures issue(s)." >&2
      exit 1
    fi
    echo "verify-ide-integrity: all checks passed."
  '';
in {
  # Add ability to used TouchID for sudo authentication
  security.pam.services.sudo_local.touchIdAuth = true;

  # Declarative macOS Application Firewall (ALF).
  # Re-enforced on every `darwin-rebuild switch`, preventing social-engineering
  # "toggle firewall off" drift from persisting across rebuilds.
  # Loopback (127.0.0.1 / ::1) traffic (e.g. aria2 RPC, local proxies) is unaffected.
  networking.applicationFirewall = {
    enable = true;
    blockAllIncoming = true;
    enableStealthMode = true;
    # Defense-in-depth if blockAllIncoming is ever toggled off temporarily.
    allowSigned = false;
    allowSignedApp = false;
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
      primary_user=${lib.escapeShellArg config.system.primaryUser}
      target_user="''${SUDO_USER:-$primary_user}"
      failures=0

      run_tcc_reset() {
        local scope="$1"
        local svc="$2"
        shift 2
        local out rc
        out=$("$@" /usr/bin/tccutil reset "$svc" 2>&1)
        rc=$?
        if [ "$rc" -eq 0 ]; then
          printf '[ok]   %-6s %s\n' "$scope" "$svc"
        else
          printf '[FAIL] %-6s %s (exit %d): %s\n' "$scope" "$svc" "$rc" "$out" >&2
          failures=$((failures + 1))
        fi
      }

      user_services=(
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

      system_services=(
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
        tcc_uid="$(/usr/bin/id -u -- "$target_user")"
        echo "Resetting user-scoped TCC services for $target_user (uid $tcc_uid)..."
        for svc in "''${user_services[@]}"; do
          run_tcc_reset user "$svc" \
            /bin/launchctl asuser "$tcc_uid" /usr/bin/sudo --user="$target_user" --set-home --
        done

        echo "Resetting system-scoped TCC services (excluding App Management)..."
        for svc in "''${system_services[@]}"; do
          run_tcc_reset system "$svc"
        done
      else
        echo "Resetting user-scoped TCC services for $(/usr/bin/id -un)..."
        for svc in "''${user_services[@]}"; do
          run_tcc_reset user "$svc"
        done
        echo "Note: skipped system-scoped TCC services (Accessibility, FDA, ScreenCapture, etc.). Re-run with 'sudo tcc-reset-all' to reset those too." >&2
      fi

      if [ "$failures" -gt 0 ]; then
        echo "tcc-reset-all finished with $failures error(s); check service names above." >&2
        exit 1
      fi
    '')
    verifyIdeIntegrity
  ];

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
        "/bin/launchctl setenv NPM_CONFIG_IGNORE_SCRIPTS true; /bin/launchctl setenv NPM_CONFIG_AUDIT true; /bin/launchctl setenv PNPM_CONFIG_IGNORE_SCRIPTS true"
      ];
      RunAtLoad = true;
    };
  };

  # Layer 2 automatic login integrity check: invokes the immutable `/nix/store`
  # binary directly on every user login, records full output to
  # `~/Library/Logs/verify-ide-integrity.log`, and posts a macOS notification
  # only when a check fails.
  launchd.user.agents.verify-ide-integrity = {
    serviceConfig = {
      Label = "org.nix-darwin.verify-ide-integrity";
      ProgramArguments = [
        "/bin/sh"
        "-c"
        ''
          mkdir -p "$HOME/Library/Logs"
          log="$HOME/Library/Logs/verify-ide-integrity.log"
          {
            echo "=== verify-ide-integrity run: $(/bin/date -u '+%Y-%m-%dT%H:%M:%SZ') ==="
            ${verifyIdeIntegrity}/bin/verify-ide-integrity
          } > "$log" 2>&1 || /usr/bin/osascript -e 'display notification "Issues detected; inspect ~/Library/Logs/verify-ide-integrity.log" with title "verify-ide-integrity FAILED"'
        ''
      ];
      RunAtLoad = true;
    };
  };

  # Disable macOS Analytics & CrashReporter submission to Apple and app developers
  # (matches Privacy & Security -> Analytics & Improvements -> Share Mac Analytics /
  # Share with app developers = OFF).
  system.activationScripts.postActivation.text = lib.mkAfter ''
    /usr/bin/defaults write "/Library/Application Support/CrashReporter/DiagnosticMessagesHistory" AutoSubmit -bool false
    /usr/bin/defaults write "/Library/Application Support/CrashReporter/DiagnosticMessagesHistory" ThirdPartyDataSubmit -bool false
  '';

  # Set your time zone.
  time.timeZone = "Asia/Bangkok";

  system = {
    stateVersion = 6;

    defaults = {
      menuExtraClock.Show24Hour = true; # show 24 hour clock

      # Customize dock
      dock = {
        autohide = true;
        show-recents = false; # disable recent apps

        # Customize Hot Corners(触发角, 鼠标移动到屏幕角落时触发的动作)
        # wvous-tl-corner = 2;  # top-left - Mission Control
        # wvous-tr-corner = 13;  # top-right - Lock Screen
        # wvous-bl-corner = 3;  # bottom-left - Application Windows
        # wvous-br-corner = 4;  # bottom-right - Desktop
      };

      # Customize finder
      finder = {
        _FXShowPosixPathInTitle = true; # Show full path in finder title
        AppleShowAllExtensions = true; # Show all file extensions
        FXEnableExtensionChangeWarning = false; # Disable warning when changing file extension
        QuitMenuItem = true; # Enable quit menu item
        ShowPathbar = true; # Show path bar
        ShowStatusBar = true; # Show status bar
      };

      # Customize trackpad
      trackpad = {
        # Tap - 轻触触摸板, Click - 点击触摸板
        # Clicking = true;  # Enable tap to click(轻触触摸板相当于点击)
        TrackpadRightClick = true; # enable two finger right click
        TrackpadThreeFingerDrag = true; # enable three finger drag
      };

      # Customize settings that not supported by nix-darwin directly
      # Incomplete list of macOS `defaults` commands :
      #   https://github.com/yannbertrand/macos-defaults
      NSGlobalDomain = {
        # `defaults read NSGlobalDomain "xxx"`
        "com.apple.swipescrolldirection" = true; # Enable natural scrolling(default to true)
        "com.apple.sound.beep.feedback" = 0; # Disable beep sound when pressing volume up/down key
        AppleInterfaceStyle = null; # Dark mode
        AppleKeyboardUIMode = 3; # Mode 3 enables full keyboard control.
        ApplePressAndHoldEnabled = true; # Enable press and hold

        # If you press and hold certain keyboard keys when in a text area, the key’s character begins to repeat.
        # This is very useful for vim users, they use `hjkl` to move cursor.
        # Sets how long it takes before it starts repeating.
        InitialKeyRepeat = 15; # normal minimum is 15 (225 ms), maximum is 120 (1800 ms)
        # Sets how fast it repeats once it starts.
        KeyRepeat = 3; # Normal minimum is 2 (30 ms), maximum is 120 (1800 ms)

        NSAutomaticCapitalizationEnabled = false; # Disable auto capitalization(自动大写)
        NSAutomaticDashSubstitutionEnabled = false; # Disable auto dash substitution(智能破折号替换)
        NSAutomaticPeriodSubstitutionEnabled = false; # Disable auto period substitution(智能句号替换)
        NSAutomaticQuoteSubstitutionEnabled = false; # Disable auto quote substitution(智能引号替换)
        NSAutomaticSpellingCorrectionEnabled = false; # Disable auto spelling correction(自动拼写检查)
        NSNavPanelExpandedStateForSaveMode = true; # Expand save panel by default(保存文件时的路径选择/文件名输入页)
        NSNavPanelExpandedStateForSaveMode2 = true;
      };

      # Customize settings that not supported by nix-darwin directly
      # see the source code of this project to get more undocumented options:
      #    https://github.com/rgcr/m-cli
      #
      # All custom entries can be found by running `defaults read` command.
      # or `defaults read xxx` to read a specific domain.
      CustomUserPreferences = {
        ".GlobalPreferences" = {
          # Automatically switch to a new space when switching to the application
          AppleSpacesSwitchOnActivate = true;
        };
        NSGlobalDomain = {
          # Add a context menu item for showing the Web Inspector in web views
          WebKitDeveloperExtras = true;
        };
        "com.apple.finder" = {
          ShowExternalHardDrivesOnDesktop = true;
          # ShowHardDrivesOnDesktop = true;
          # ShowMountedServersOnDesktop = true;
          # ShowRemovableMediaOnDesktop = true;
          _FXSortFoldersFirst = true;
          # When performing a search, search the current folder by default
          FXDefaultSearchScope = "SCcf";
        };
        "com.apple.desktopservices" = {
          # Avoid creating .DS_Store files on network or USB volumes
          DSDontWriteNetworkStores = true;
          DSDontWriteUSBStores = true;
        };
        "com.apple.spaces" = {
          "spans-displays" = 0; # Display have seperate spaces
        };
        "com.apple.WindowManager" = {
          EnableStandardClickToShowDesktop = 0; # Click wallpaper to reveal desktop
          StandardHideDesktopIcons = 1; # Hide items on desktop
          HideDesktop = 1; # Hide items on desktop & stage manager
          StageManagerHideWidgets = 1;
          StandardHideWidgets = 1;
        };
        "com.apple.screensaver" = {
          # Require password immediately after sleep or screen saver begins
          askForPassword = 1;
          askForPasswordDelay = 0;
        };
        "com.apple.screencapture" = {
          location = "~/Pictures";
          type = "png";
        };
        "com.apple.AdLib" = {
          allowApplePersonalizedAdvertising = false;
          allowIdentifierForAdvertising = false;
        };
        "com.apple.assistant.support" = {
          # 2 = Opted Out ("Improve Siri & Dictation" = OFF)
          "Siri Data Sharing Opt-In Status" = 2;
        };
        # Prevent Photos from opening automatically when devices are plugged in
        "com.apple.ImageCapture".disableHotPlug = true;
        # Always enforce Gatekeeper quarantine prompts for downloaded files
        "com.apple.LaunchServices".LSQuarantine = true;
      };

      loginwindow = {
        GuestEnabled = false; # Disable guest user
        SHOWFULLNAME = true; # Show full name in login window
      };
    };

    # keyboard settings is not very useful on macOS
    # the most important thing is to remap option key to alt key globally,
    # but it's not supported by macOS yet.
    keyboard = {
      enableKeyMapping = true; # enable key mapping so that we can use `option` as `control`

      # NOTE: do NOT support remap capslock to both control and escape at the same time
      # remapCapsLockToControl = false;  # remap caps lock to control, useful for emac users
      # remapCapsLockToEscape  = true;   # remap caps lock to escape, useful for vim users

      # swap left command and left alt
      # so it matches common keyboard layout: `ctrl | command | alt`
      #
      # disabled, caused only problems!
      swapLeftCommandAndLeftAlt = false;
    };
  };

  programs.fish.enable = true;
  environment.shells = [
    pkgs.fish
  ];

  # Fonts
  fonts = {
    packages = with pkgs; [
      material-design-icons

      # nerdfonts
      # https://github.com/NixOS/nixpkgs/blob/nixos-unstable-small/pkgs/data/fonts/nerd-fonts/manifests/fonts.json
      nerd-fonts.fira-code
      nerd-fonts.symbols-only
      nerd-fonts.jetbrains-mono
      # nerd-fonts.iosevka / iosevka-term / SGr-IosevkaFixed removed
      # 2026-07: unreferenced by any config, and their 216 faces pushed the
      # font count past what MS Office can enumerate (its "unable to load
      # all your fonts" limit).
      nerd-fonts.dejavu-sans-mono # was cask: font-dejavu-sans-mono-nerd-font

      # CJK & general fonts (migrated from Homebrew casks)
      # NOTE: bare `fira-code` and `jetbrains-mono` are covered by the
      # nerd-fonts.* variants above. Both are dropped here because plain
      # `jetbrains-mono` pulls in afdko, whose test suite fails on macOS 27.
      dejavu_fonts

      # noto-fonts (the global-scripts pack) removed 2026-07: unreferenced,
      # 229 files incl. 93 variable fonts Office handles poorly; macOS
      # system fonts cover common scripts, Noto CJK below covers CJK.
      # NOT noto-fonts-cjk-{sans,serif}(-static): all nixpkgs variants ship
      # CFF collections (.ttc/OTC), which MS Office cannot parse — see the
      # comment in pkgs/noto-cjk-otf.nix. This custom package provides the
      # same "Noto Sans/Serif CJK JP/SC" families as single OTFs instead.
      my.pkgs.noto-cjk-otf
      noto-fonts-color-emoji
      # Free substitutes for Windows Japanese fonts (ＭＳ (Ｐ)ゴシック /
      # ＭＳ 明朝) in non-Office apps. Note MS Office doesn't need these:
      # it bundles the real MS fonts privately in its DFonts folder.
      # BIZ UD(P)Gothic is Morisawa's MS-Office-tuned Gothic substitute;
      # IPAex covers Mincho (BIZ UD Mincho is not in nixpkgs).
      biz-ud-gothic
      ipaexfont
      font-awesome
      hanazono
      # Roman for PDF.
      liberation_ttf
      fira-code
      fira-code-symbols
      # source-han-{sans,serif,mono} intentionally omitted: nixpkgs ships
      # them as CFF super-OTCs (SourceHanSans.ttc etc.), which MS Office
      # cannot parse (same issue as the variable Noto CJK OTCs above), and
      # their glyphs are identical to the Noto CJK static packages — Source
      # Han and Noto CJK are the same typefaces under different family names.
      source-han-code-jp
      wqy_microhei
      wqy_zenhei
      # Only the Mono SC family (what Firefox references) — the full
      # sarasa-gothic ships 480 faces; see pkgs/sarasa-mono-sc.nix.
      my.pkgs.sarasa-mono-sc
      arphic-ukai
      arphic-uming
      unfonts-core
    ];
  };
}
