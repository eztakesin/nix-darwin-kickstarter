#!/usr/bin/env bash
set -euo pipefail

repo_root="$(git rev-parse --show-toplevel 2>/dev/null || cd "$(dirname "$0")/.." && pwd)"
target="${FLAKE_TARGET:-cobalt-darwin}"

echo "=== Step 1: nix flake check ==="
nix flake check "$repo_root/macbook" 2>&1 | tail -10

echo "=== Step 2: darwin build ($target) ==="
nix build "$repo_root/macbook#darwinConfigurations.$target.system" 2>&1 | tail -10
echo "DONE"
