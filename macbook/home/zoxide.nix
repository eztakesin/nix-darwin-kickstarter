{...}: {
  # Fast cd command that learns your habits
  programs.zoxide = {
    enable = true;
    inherit (import ./lib-shell-sync.nix) enableBashIntegration enableFishIntegration enableZshIntegration;
  };
}
