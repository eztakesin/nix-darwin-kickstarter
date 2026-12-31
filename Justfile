# Command recipes for the Apple Silicon cobalt-darwin configuration.

flakeTarget := env("FLAKE_TARGET", "cobalt-darwin")
systemProfile := "/nix/var/nix/profiles/system"
gcRetention := "7d"

# Print available recipes.
[private]
default:
  @just --list

# Build the selected darwinConfiguration without switching. `path:` on purpose: a plain
# ./macbook is a git flake and would not see the git-ignored macbook/my/private.nix.
[group('darwin')]
build target=flakeTarget:
  nix build "path:$PWD/macbook#darwinConfigurations.{{target}}.system"

# Build without switching and report what a switch would change (agents, daemons, nix.conf, packages).
[group('darwin')]
preflight *args:
  fish scripts/preflight-rebuild.fish {{args}}

# Format all Nix expressions and verify clean style compliance.
[group('nix')]
fmt:
  nix fmt ./macbook

# Refresh every flake lock entry in macbook/flake.lock.
[group('nix')]
update-all:
  nix flake update --flake ./macbook

# Update one named flake input inside macbook/flake.lock.
[group('nix')]
update-input name:
  nix flake update {{name}} --flake ./macbook

# Inspect generational history for the active darwin system profile.
[group('nix')]
generations:
  nix profile history --profile {{systemProfile}}

# Launch an interactive Nix REPL preloaded with the locked nixpkgs tree.
[group('nix')]
repl:
  nix repl --expr 'builtins.getFlake ("path:" + toString ./macbook)'

# Prune system generations older than one week and reclaim unreferenced store paths.
[group('nix')]
prune-store:
  sudo nix profile wipe-history --profile {{systemProfile}} --older-than={{gcRetention}}
  sudo nix-collect-garbage --delete-older-than={{gcRetention}}
  nix-collect-garbage --delete-older-than={{gcRetention}}

# List automatic garbage-collector roots linked into the store.
[group('nix')]
roots:
  ls -la /nix/var/nix/gcroots/auto/
