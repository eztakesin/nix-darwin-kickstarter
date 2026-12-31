# System CLI & immutable GUI bundle deployment into root-owned `/Applications/Nix Apps`,
# login bundle integrity/IoC checks (`verify-ide-integrity`), and Homebrew integrations
# when `my.features.distributable` is false.
{
  lib,
  pkgs,
  my,
  ...
}: let
  isDistributable = (my.features or {}).distributable or true;

  ideIntegrityBin = pkgs.writeShellScriptBin "verify-ide-integrity" ''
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
      "$nix_apps_dir/VSCodium.app" \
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
  # CLI tools are primarily managed by Nix.
  # Homebrew is used for: macOS-specific GUI apps (casks), the container
  # runtime, and a few formulae not (yet) usable via Nix on aarch64-darwin.
  environment.systemPackages = with pkgs;
    [
      # fish itself is installed by programs.fish.enable (workstation.nix) — the
      # nix-darwin module adds it to systemPackages, which keeps the login
      # shell path /run/current-system/sw/bin/fish valid.
      # neovim/git/fd/ripgrep/jq/starship are managed by home-manager
      # programs.* modules (home/) — do not also list them here.
      # All Nix-managed GUI .app bundles (including kitty, IDEs, pinentry-mac,
      # and desktop apps) are installed below via environment.systemPackages so
      # they deploy root-owned and read-only under /Applications/Nix Apps/.

      # Developer & diagnostic utilities
      alejandra

      # ── Migrated from Homebrew formulae ──────────────────────────────────────
      # Nix does NOT select bottles by macOS version, so these install fine on the
      # macOS 27 pre-release — where the brew formulae fail with ":dunno" (a failure
      # that `brew update-reset` / `--build-from-source` do not fix).
      gnupatch # was brew: gpatch — provides `patch` (GNU), NOT a `gpatch` binary
      gitRepo # was brew: repo (Google's multi-repo tool)
      python3Packages.chardet # was brew: chardet
      phpPackages.composer # was brew: composer (pulls in PHP as a runtime dep)
      mas # was brew: mas (Mac App Store CLI; darwin-only package)
      ideviceinstaller # was brew: ideviceinstaller (install apps on iOS devices)
      tcpdump # was brew: tcpdump — run as `sudo tcpdump`
      yubikey-manager # was brew: ykman — provides `ykman`.
      # ^ If you hit a YubiKey "card error" after rebuild, the Nix build's PCSC
      #   linkage may differ from brew's — just move `ykman` back to brews if so.
      yubikey-personalization # was brew: ykpers — provides `ykpersonalize`

      procs
      dust
      smartmontools
      pciutils
      usbutils
      moreutils
      # curl 替代, Friendly and fast tool for sending HTTP requests
      xh
      pv
      tree
      lsof
      bc
      file
      rsync
      dnsutils
      gnupg
      age
      # age identities on YubiKey PIV slots (decrypt = card + PIN + touch);
      # must be on PATH for sops/age to find the plugin. See
      # manuals/sops-mnemonic.md for the full mnemonic-encryption workflow.
      age-plugin-yubikey
      pwgen
      sops
      ssh-to-age
      libarchive
      zstd
      squashfsTools
      # iftop 替代, CLI utility for displaying current network utilization
      bandwhich
      # mtr 替代, Network diagnostics tool
      trippy

      # ── Layer 2: Root-owned, read-only Nix GUI .app bundles ──────────────────
      # Installing ALL Nix-managed GUI apps in `environment.systemPackages` causes
      # nix-darwin's `applications` activation script to rsync them into
      # `/Applications/Nix Apps/` owned by `root:admin` with `--chmod=-w`, leaving
      # user-writable `~/Applications/Home Manager Apps/` empty.
      # This blocks same-user malware (e.g. CCCS TA25-0064 / InvisibleFerret
      # `ss_inz`) from editing `@vscode/deviceid/dist/index.js` or any other
      # Nix GUI app bundle in place.
      #
      # Known macOS boundary: `/Applications` itself is `drwxrwxr-x root:admin`,
      # so a process running as an `admin`-group user cannot modify files inside
      # `/Applications/Nix Apps/*.app`, but could rename/swap the whole `Nix Apps`
      # folder. `verify-ide-integrity` (this file, also run at login via
      # launchd) detects swaps by verifying `uid=0` on `/Applications/Nix Apps`,
      # byte-for-byte checksum parity against `/run/current-system/Applications/`,
      # plus pinned Apple Team IDs (`codesign -R`) and `spctl --assess`.
      #
      # Home Manager manages settings/extensions for VS Code, Cursor, and kitty
      # with `package = null`. After first switch, remove any stale copies left in
      # `~/Applications/Home Manager Apps/` and re-pin Dock icons to
      # `/Applications/Nix Apps/`.

      # Open-source / redistributable GUI applications in root-owned /Applications/Nix Apps
      opencode-desktop
      protonmail-desktop
      kitty
      pinentry_mac
      easylpac
      my.pkgs.xournalpp-app
      iina
      inkscape-with-extensions
      rayburst
      mpv
      qbittorrent-enhanced
      thunderbird
      wireshark
      xournalpp
      ideIntegrityBin
    ]
    ++ lib.optionals isDistributable [vscodium]
    ++ lib.optionals (!isDistributable) [
      vscode
      code-cursor
      zoom-us
    ];

  environment.variables = {
    EDITOR = "nvim";
  };

  # NOTE: environment.shells is defined once in workstation.nix (next to
  # programs.fish.enable) — do not also set it here, or it merges to a duplicate.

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
            ${ideIntegrityBin}/bin/verify-ide-integrity
          } > "$log" 2>&1 || /usr/bin/osascript -e 'display notification "Issues detected; inspect ~/Library/Logs/verify-ide-integrity.log" with title "verify-ide-integrity FAILED"'
        ''
      ];
      RunAtLoad = true;
    };
  };

  # Declarative Homebrew packages (enabled only for personal opt-in machines with distributable = false).
  # Homebrew: only for packages that don't work well with Nix on macOS
  homebrew = lib.mkIf (!isDistributable) {
    enable = true;
    onActivation = {
      autoUpdate = true;
      upgrade = true;
    };
    brews = [
      "docker"
      "colima"
      "python" # kept for brew compatibility (use Nix `python3` if you prefer)
      "github-markdown-toc"
    ];
    # Casks just download apps/installers — they do NOT use version-keyed bottles,
    # so NONE of these are affected by the macOS 27 ":dunno" problem; they install
    # fine as-is.
    casks = [
      "firefox@nightly"
      "google-chrome@canary"
      "tor-browser"
      "discord@canary"
      "microsoft-teams"
      "gstreamer-runtime"
      "obs"
      "vlc"
      # Desktop publishing — nixpkgs scribus is meta.broken on
      # aarch64-darwin (and uncached); the cask ships the official
      # upstream binary.
      "scribus"
      "claude"
      "copilot-cli"
      "android-studio"
      "protonvpn"
      "tapmap"
      # NOTE: Most fonts moved to Nix — see workstation.nix `fonts.packages`.
      # The following stay on Homebrew: no confirmed standalone nixpkgs package.
      # (font-material-symbols is Google's Material Symbols, distinct from the
      # material-design-icons already in fonts.packages.)
      "font-material-symbols"
      "font-klee-one"
      "font-yusei-magic"
      "font-material-design-icons-webfont"
      "font-noto-sans-mono"
      "font-source-sans-3"
    ];
  };
}
