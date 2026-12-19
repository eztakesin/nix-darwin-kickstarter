{...}: {
  # TODO: Simple terminal UI for git commands
  programs.lazygit = {
    enable = true;
    # Fetching from GitHub needs a YubiKey touch (git.nix, gh.nix); lazygit's
    # background fetch would ask for one every minute.
    settings.git.autoFetch = false;
  };
}
