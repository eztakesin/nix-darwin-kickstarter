{
  config,
  lib,
  pkgs,
  ...
}: let
  # Shared provider plugin cache (e.g. azurerm ~200 MB, cloudflare) so
  # layered OpenTofu directories do not re-download identical providers.
  # Kept under XDG cache to avoid polluting project trees or backups.
  tofuPluginCacheDir = "${config.xdg.cacheHome}/opentofu-plugins";
in {
  # Multi-cloud DevOps & IaC toolchain (Azure + Cloudflare).
  #
  # Complementary tools already declared elsewhere (kept single-sourced to
  # avoid duplicate package entries):
  #   - azure-cli                 -> home/core.nix
  #   - sops / age / age-plugin-* -> modules/darwin/app-integrity.nix & home/sops.nix
  #   - jq                        -> home/jq.nix
  #   - rust + zig cross-compile  -> home/rust.nix
  home.packages = builtins.map (p: pkgs.${p}) [
    # Open-source Terraform-compatible IaC engine (`tofu`) for unified
    # Azure + Cloudflare resource orchestration.
    "opentofu"
    # Static linter for OpenTofu / Terraform HCL files.
    "tflint"
    # Official HCL language server for Neovim / VS Code editing.
    "terraform-ls"
    # Cloudflare CLI for Workers, Durable Objects, R2, and D1 workflows.
    "wrangler"
    # Static analysis for Bash/POSIX scripts (also backs the VS Code
    # `timonwong.shellcheck` extension declared in home/core.nix).
    "shellcheck"
  ];

  home.sessionVariables = {
    TF_PLUGIN_CACHE_DIR = tofuPluginCacheDir;
  };

  # OpenTofu aborts `tofu init` if TF_PLUGIN_CACHE_DIR points to a path
  # that does not exist yet. Create it declaratively during activation.
  home.activation.opentofuPluginCacheDir = lib.hm.dag.entryAfter ["writeBoundary"] ''
    mkdir -p "${tofuPluginCacheDir}"
  '';
}
