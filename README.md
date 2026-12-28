# Cobalt for Apple Silicon (`nix-darwin-kickstarter`)

Declarative, reproducible macOS workstation configuration for Apple Silicon (`aarch64-darwin`) Macs built on `nix-darwin`, `home-manager`, and Nix flakes.

## Separation of Public and Personal Data (`M2` Split)

All tracked files stay strictly redistributable (`features.distributable = true`):

- [`macbook/my/public.nix`](macbook/my/public.nix) defines clean, neutral defaults (`hostName = "cobalt-darwin"`, `username = "operator"`, UTC timezone, FOSS/redistributable software only, zero telemetry).
- [`macbook/my/example.private.nix`](macbook/my/example.private.nix) documents how to create a git-ignored `macbook/my/private.nix` for your own hostname, account, GPG key fingerprint, YubiKey PIV age recipients, and opt-in proprietary tools (`features.distributable = false`).
- `cobalt-darwin-dist` evaluates directly from `my/public.nix` and deliberately ignores any local `my/private.nix`.

## Flake Targets (Apple Silicon `aarch64-darwin` Only)

```sh
# Redistributable baseline (public defaults only)
nix build ./macbook#darwinConfigurations.cobalt-darwin-dist.system
sudo ./result/sw/bin/darwin-rebuild switch --flake ./macbook#cobalt-darwin-dist

# Local host target (merges macbook/my/private.nix when present)
nix build ./macbook#darwinConfigurations.cobalt-darwin.system
sudo ./result/sw/bin/darwin-rebuild switch --flake ./macbook#cobalt-darwin
```

## Security & Integrity Architecture

- **Nix Daemon & Supply Chain** (`macbook/modules/darwin/daemon.nix`): pinned flake inputs, signature enforcement (`require-sigs = true`), automated weekly GC, and Apple Silicon Linux builder support.
- **Perimeter & Privacy Controls** (`macbook/modules/darwin/perimeter.nix`): Touch ID `sudo`, declarative macOS Application Firewall (`blockAllIncoming`, stealth mode), quarantine enforcement, disabled personalized ad tracking and Siri telemetry, plus on-demand `tcc-reset-all`.
- **Application Integrity & npm Hardening** (`macbook/modules/darwin/app-integrity.nix`): root-owned `/Applications/Nix Apps/`, login `verify-ide-integrity` parity + Team ID signature verification, and GUI `launchctl` environment hardening (`NPM_CONFIG_IGNORE_SCRIPTS=true`, `NPM_CONFIG_MIN_RELEASE_AGE=7`).
- **Rollback Helper**: run `bash scripts/rollback-darwin-hardening.sh --help` to review or revert LaunchAgent hardening or switch back to a previous system generation.
