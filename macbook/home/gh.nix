{pkgs, ...}: {
  # GitHub without a stored token (2026-12-19, owner: "本机 gh 收窄权限").
  #
  # Before: `gh auth login` kept a broad OAuth token (repo, read:org, gist,
  # workflow: every repository the account can reach) in the login keychain,
  # readable by any same-user process without the YubiKey, and gh doubled as
  # git's credential helper, so every https push used it.
  #
  # Now:
  #   - git talks to our own GitHub owners over SSH with the YubiKey FIDO2 key
  #     (ssh.nix "github.com", git.nix url.*.insteadOf): no token for git at all,
  #     one touch per fetch/push;
  #   - gh gets a fine-grained token from the sops store for each call (the
  #     fish function below, one touch), limited to the repositories and
  #     permissions it needs. GH_TOKEN reaches only that gh process.
  # One-time, by the owner: `cd ~/secrets; secret-save gh-pat`, then
  # `gh auth logout` and revoke "GitHub CLI" under GitHub Settings >
  # Applications > Authorized OAuth Apps.
  programs.gh = {
    enable = true;
    gitCredentialHelper.enable = false;
    settings = {
      version = 1;
      git_protocol = "ssh";
      prompt = "enabled";
      prefer_editor_prompt = "disabled";
      aliases = {
        co = "pr checkout";
      };
      color_labels = "disabled";
    };
  };

  programs.fish.functions.gh = {
    description = "gh with the fine-grained token from the sops store (one YubiKey touch)";
    wraps = "gh";
    body = ''
      set -l token (secret-show gh-pat | string collect)
      if test -z "$token"
          echo "gh: no token (secret-show gh-pat failed)" >&2
          return 1
      end
      GH_TOKEN=$token command gh $argv
    '';
  };
}
