#!/usr/bin/env bash
# rollback-darwin-hardening.sh — Inspect or temporarily revert macOS hardening protections.
# Supports unloading LaunchAgent npm-hardening-env / verify-ide-integrity, listing generations,
# or rolling back to a specified nix-darwin system generation.
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: bash scripts/rollback-darwin-hardening.sh <command> [args]

Commands:
  status                    Show current launchd hardening agents and recent generations
  disable-npm-env           Unload launchd org.nix-darwin.npm-hardening-env and unset launchctl vars
  disable-ide-check         Unload launchd org.nix-darwin.verify-ide-integrity
  list-generations          List available nix-darwin system generations
  switch-generation <NUM>   Roll back /nix/var/nix/profiles/system to generation <NUM> (requires sudo)
EOF
}

cmd="${1:-}"
case "$cmd" in
  status)
    echo "=== LaunchAgents ==="
    launchctl list | grep -E 'org\.nix-darwin\.(npm-hardening-env|verify-ide-integrity)' || echo "(none loaded)"
    echo "=== launchctl npm env ==="
    for v in NPM_CONFIG_IGNORE_SCRIPTS NPM_CONFIG_MIN_RELEASE_AGE NPM_CONFIG_AUDIT PNPM_CONFIG_IGNORE_SCRIPTS; do
      printf '  %-28s = %s\n' "$v" "$(launchctl getenv "$v" || echo '<unset>')"
    done
    ;;
  disable-npm-env)
    plist="$HOME/Library/LaunchAgents/org.nix-darwin.npm-hardening-env.plist"
    launchctl bootout "gui/$(id -u)/org.nix-darwin.npm-hardening-env" 2>/dev/null || launchctl unload "$plist" 2>/dev/null || true
    for v in NPM_CONFIG_IGNORE_SCRIPTS NPM_CONFIG_MIN_RELEASE_AGE NPM_CONFIG_AUDIT PNPM_CONFIG_IGNORE_SCRIPTS; do
      launchctl unsetenv "$v" || true
    done
    echo "Reverted launchd npm/pnpm environment hardening for current GUI session."
    echo "Note: ~/.npmrc managed by home-manager stays active until darwin-rebuild with custom overrides."
    ;;
  disable-ide-check)
    plist="$HOME/Library/LaunchAgents/org.nix-darwin.verify-ide-integrity.plist"
    launchctl bootout "gui/$(id -u)/org.nix-darwin.verify-ide-integrity" 2>/dev/null || launchctl unload "$plist" 2>/dev/null || true
    echo "Unloaded org.nix-darwin.verify-ide-integrity LaunchAgent."
    ;;
  list-generations)
    nix profile history --profile="/nix/var/nix/profiles/system"
    ;;
  switch-generation)
    gen="${2:-}"
    [ -n "$gen" ] || { echo "Missing generation number." >&2; exit 2; }
    sudo darwin-rebuild switch --switch-generation "$gen"
    ;;
  ""|-h|--help)
    usage
    ;;
  *)
    echo "Unknown command: $cmd" >&2
    usage >&2
    exit 2
    ;;
esac
