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
    FIND_BIN=${pkgs.findutils}/bin/find
    GREP_BIN=${pkgs.gnugrep}/bin/grep
    JQ_BIN=${pkgs.jq}/bin/jq
    RSYNC_BIN=${pkgs.rsync}/bin/rsync
    issue_count=0

    app_root="''${VERIFY_NIX_APPS_DIR:-/Applications/Nix Apps}"
    store_root="''${VERIFY_SYSTEM_APPS_DIR:-/run/current-system/Applications}"

    check_signature() {
      local bundle="$1"
      local expected_team="$2"
      local req_expr="=anchor apple generic and certificate leaf[subject.OU] = \"$expected_team\""
      if ! /usr/bin/codesign --verify --deep --strict -R "$req_expr" "$bundle" >/dev/null 2>&1; then
        echo "[FAIL] codesign Team ID ($expected_team) failed: $bundle" >&2
        issue_count=$((issue_count + 1))
      else
        echo "[OK]   codesign + Team ID ($expected_team) valid: $bundle"
      fi
      if ! /usr/sbin/spctl --assess --type execute "$bundle" >/dev/null 2>&1; then
        echo "[FAIL] Gatekeeper assessment failed: $bundle" >&2
        issue_count=$((issue_count + 1))
      else
        echo "[OK]   spctl accepted: $bundle"
      fi
    }

    check_store_parity() {
      local app_name="$1"
      local deployed="$app_root/$app_name"
      local canonical="$store_root/$app_name"
      if [ ! -e "$canonical" ]; then
        echo "[WARN] canonical store app absent: $canonical" >&2
        return
      fi
      if [ -e "$deployed/.DS_Store" ] || [ -L "$deployed/.DS_Store" ]; then
        local ds_owner
        ds_owner="$(/usr/bin/stat -f '%u' "$deployed/.DS_Store" 2>/dev/null || echo 99999)"
        if [ -L "$deployed/.DS_Store" ] || [ ! -f "$deployed/.DS_Store" ] || [ -s "$deployed/.DS_Store" ] || [ "$ds_owner" -ne 0 ]; then
          echo "[FAIL] anomalous root .DS_Store inside $deployed" >&2
          issue_count=$((issue_count + 1))
        fi
      fi
      local parity_diff
      parity_diff="$("$RSYNC_BIN" --dry-run --itemize-changes --checksum --copy-unsafe-links --archive --delete --no-perms --no-owner --no-group --no-times --exclude='/.DS_Store' "$canonical/" "$deployed/" 2>&1)"
      local rc=$?
      if [ "$rc" -ne 0 ] || [ -n "$parity_diff" ]; then
        echo "[FAIL] store parity drift for $deployed" >&2
        printf '%s\n' "$parity_diff" | head -20 >&2
        issue_count=$((issue_count + 1))
      else
        echo "[OK]   store parity verified: $app_name"
      fi
    }

    echo "=== [1] Immutable Nix GUI Bundles ($app_root) ==="
    if [ -d "$app_root" ]; then
      if [ "$(/usr/bin/stat -f '%u' "$app_root")" -ne 0 ]; then
        echo "[FAIL] $app_root must be owned by root (uid 0)" >&2
        issue_count=$((issue_count + 1))
      else
        echo "[OK]   $app_root owned by root"
      fi
    else
      echo "[FAIL] missing $app_root" >&2
      issue_count=$((issue_count + 1))
    fi

    checked=0
    if [ -d "$store_root" ]; then
      for orig in "$store_root"/*.app; do
        [ -e "$orig" ] || continue
        name="$(basename "$orig")"
        deployed="$app_root/$name"
        checked=$((checked + 1))
        if [ ! -e "$deployed" ]; then
          echo "[MISS] $deployed missing" >&2
          issue_count=$((issue_count + 1))
          continue
        fi
        owner="$(/usr/bin/stat -f '%u' "$deployed")"
        if [ "$owner" -ne 0 ]; then
          echo "[FAIL] $deployed owned by uid $owner (expected 0)" >&2
          issue_count=$((issue_count + 1))
        elif [ -w "$deployed" ] && [ "$(/usr/bin/id -u)" -ne 0 ]; then
          echo "[FAIL] $deployed is user-writable" >&2
          issue_count=$((issue_count + 1))
        else
          echo "[OK]   $deployed immutable (uid 0)"
        fi
        check_store_parity "$name"
        case "$name" in
          "Visual Studio Code.app") check_signature "$deployed" "UBF8T346G9" ;;
          "Cursor.app") check_signature "$deployed" "VDXQ22DGB9" ;;
        esac
      done
    fi

    if [ "$checked" -gt 0 ] && [ -d "$app_root" ]; then
      for item in "$app_root"/*.app; do
        [ -e "$item" ] || continue
        name="$(basename "$item")"
        if [ ! -e "$store_root/$name" ]; then
          echo "[FAIL] unexpected non-store app in $app_root: $item" >&2
          issue_count=$((issue_count + 1))
        fi
      done
    fi

    hm_apps="$HOME/Applications/Home Manager Apps"
    if [ -d "$hm_apps" ]; then
      stale="$("$FIND_BIN" "$hm_apps" -maxdepth 1 -name '*.app' -print 2>/dev/null || true)"
      if [ -n "$stale" ]; then
        echo "[WARN] stale bundles in $hm_apps:" >&2
        printf '%s\n' "$stale" | sed 's/^/       /' >&2
      else
        echo "[OK]   no user-writable bundles in $hm_apps"
      fi
    fi

    echo "=== [2] Signed Third-Party Applications (/Applications) ==="
    for spec in \
      "/Applications/Antigravity.app|EQHXZ8M8AV" \
      "/Applications/Claude.app|Q6L2SF6YDW" \
      "/Applications/Discord Canary.app|53Q6R32WPB"; do
      target="''${spec%%|*}"
      team="''${spec##*|}"
      [ -e "$target" ] || continue
      check_signature "$target" "$team"
    done

    echo "=== [3] @vscode/deviceid IoC Scan ==="
    ioc_re='\bss_inz\b|\bss_eval\b|\bss_upf\b|\bss_upd\b|recursiveHttpUpload|verify-human/5-74|process\.env\.jsbot|BCGZ1\||AppleAccountSync|eslint-runner\.js|vs_cache|02e4f3e7-9442-4f9c-a6f4-4fa136605d1c|138\.226\.247\.154'
    for bundle in \
      "$app_root/Visual Studio Code.app" \
      "$app_root/Cursor.app" \
      "$app_root/VSCodium.app" \
      "/Applications/Antigravity.app"; do
      [ -d "$bundle" ] || continue
      while IFS= read -r jsfile; do
        if "$GREP_BIN" -qE "$ioc_re" "$jsfile" 2>/dev/null; then
          echo "[ALERT] IoC hit in $jsfile" >&2
          issue_count=$((issue_count + 1))
        fi
      done < <("$FIND_BIN" "$bundle" -path '*deviceid*' -name '*.js' -type f 2>/dev/null)
    done

    echo "=== [4] Audit User AI / MCP / Hook / _npx Paths ==="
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
      if "$GREP_BIN" -qE "$ioc_re" "$cfg" 2>/dev/null; then
        echo "[ALERT] IoC hit in $cfg" >&2
        issue_count=$((issue_count + 1))
      else
        echo "[OK]   clean: $cfg"
      fi
      "$JQ_BIN" -r '
        def fmt: (.command // .url // "unknown") + (if (.args | type) == "array" and (.args | length) > 0 then " " + (.args | map(tostring) | join(" ")) else "" end);
        (if (.mcpServers | type) == "object" then .mcpServers | to_entries[] | "       mcpServer: \(.key) -> \(.value | fmt)" else empty end),
        (if (.projects | type) == "object" then .projects | to_entries[] | .key as $p | (.value.mcpServers // {}) | if type == "object" then to_entries[] | "       projectMcp[\($p)]: \(.key) -> \(.value | fmt)" else empty end else empty end),
        (if (.hooks | type) == "object" then .hooks | to_entries[] | .key as $e | (.value | if type == "array" then .[] else . end) | if (type == "object" and (.hooks | type) == "array") then .matcher as $m | .hooks[] | "       hook[\($e)\(if $m then ":" + ($m|tostring) else "" end)]: \(.type // "cmd") -> \(.command // "n/a")" elif type == "object" then "       hook[\($e)]: \(.type // "cmd") -> \(.command // "n/a")" else "       hook[\($e)]: \(tostring)" end else empty end)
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
        for d in "$autodir"/*; do
          [ -d "$d" ] || continue
          deps="$("$JQ_BIN" -r '(.dependencies // {}) | to_entries | map("\(.key)@\(.value)") | join(", ")' "$d/package.json" 2>/dev/null || echo "unknown")"
          echo "       _npx/$(basename "$d"): $deps"
        done
      fi
      if [ "$autodir" = "$HOME/.gemini/antigravity" ]; then
        hits="$("$FIND_BIN" "$autodir" -maxdepth 3 \( -name brain -o -name conversations -o -name implicit -o -name code_tracker -o -name annotations -o -name browser_recordings \) -prune -o -type f -size -2M -exec "$GREP_BIN" -IlE "$ioc_re" {} + 2>/dev/null | head -10 || true)"
      else
        hits="$("$GREP_BIN" -rIlE "$ioc_re" "$autodir" 2>/dev/null | head -10 || true)"
      fi
      if [ -n "$hits" ]; then
        echo "[ALERT] IoC hit under $autodir:" >&2
        printf '%s\n' "$hits" | sed 's/^/       /' >&2
        issue_count=$((issue_count + 1))
      else
        echo "[OK]   clean: $autodir"
      fi
    done

    if [ "$issue_count" -gt 0 ]; then
      echo "verify-ide-integrity found $issue_count issue(s)." >&2
      exit 1
    fi
    echo "verify-ide-integrity: all checks passed."
  '';
in {
  environment.systemPackages = with pkgs;
    [
      # Developer & diagnostic utilities
      alejandra
      gnupatch
      gitRepo
      python3Packages.chardet
      phpPackages.composer
      mas
      ideviceinstaller
      tcpdump
      yubikey-manager
      yubikey-personalization
      procs
      dust
      smartmontools
      pciutils
      usbutils
      moreutils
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
      age-plugin-yubikey
      pwgen
      sops
      ssh-to-age
      libarchive
      zstd
      squashfsTools
      bandwhich
      trippy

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
  homebrew = lib.mkIf (!isDistributable) {
    enable = true;
    onActivation = {
      autoUpdate = true;
      upgrade = true;
    };
    brews = [
      "docker"
      "colima"
      "python"
      "github-markdown-toc"
    ];
    casks = [
      "firefox@nightly"
      "google-chrome@canary"
      "tor-browser"
      "discord@canary"
      "microsoft-teams"
      "gstreamer-runtime"
      "obs"
      "vlc"
      "scribus"
      "claude"
      "copilot-cli"
      "android-studio"
      "protonvpn"
      "tapmap"
      "font-material-symbols"
      "font-klee-one"
      "font-yusei-magic"
      "font-material-design-icons-webfont"
      "font-noto-sans-mono"
      "font-source-sans-3"
    ];
  };
}
