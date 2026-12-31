# Template for machine-local personal configuration (`macbook/my/private.nix`, git-ignored).
# Copy this file to `macbook/my/private.nix` and fill in your local identity before building `#cobalt-darwin`.
{
  hostName = "cobalt-workstation";
  user = {
    username = "alice";
    fullName = "Alice";
    email = "alice@example.org";
    timeZone = "UTC";
  };
  # GPG identities. Each entry corresponds to one YubiKey.
  # Verify with: gpg --card-status (while that YubiKey is plugged in)
  gpg = {
    personal = {
      fingerprint = ""; # 40-char OpenPGP primary fingerprint from `gpg --card-status`
      name = "Alice";
      email = "alice@example.org";
    };

    # Any other identity of this machine is local and stays out of this public
    # repository: see the include of git-local.inc in home/git.nix.
  };
  git = {
    # Optional path to a machine-local git include (e.g. mode 0600 SSH remote rewrites).
    localInclude = "";
  };
  sops = {
    # Named age recipients written into `~/secrets/.sops.yaml`.
    # `comment` is optional and is written above the key in the generated file.
    recipients = [
      # { anchor = "primary-yk"; key = "age1yubikey1..."; comment = "daily: YubiKey PIV slot (PIN + touch)"; }
      # { anchor = "paper"; key = "age1..."; comment = "disaster recovery: secret half on paper only"; }
    ];
  };
  ssh = {
    # Your own `Host` blocks for ~/.ssh/config, merged with the public defaults (`*`, github.com).
    # Keep HostName / IP addresses out of here too: they belong in ~/.ssh/config.d/hosts.
    hosts = {
      # build-box = {
      #   User = "deploy";
      #   IdentityFile = "~/.ssh/id_ed25519_sk";
      #   IdentitiesOnly = true;
      # };
    };
  };
  features = {
    # Set false on a personal machine to enable unfree tools (VS Code, Cursor, Claude Code, Android SDK, Zoom).
    distributable = true;
    enableTrading = false;
  };
}
