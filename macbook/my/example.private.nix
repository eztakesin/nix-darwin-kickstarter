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
  gpg = {
    personal = {
      fingerprint = ""; # 40-char OpenPGP primary fingerprint from `gpg --card-status`
      name = "Alice";
      email = "alice@example.org";
    };
  };
  git = {
    # Optional path to a machine-local git include (e.g. mode 0600 SSH remote rewrites).
    localInclude = "";
  };
  sops = {
    # Named age recipients written into `~/secrets/.sops.yaml`.
    recipients = [
      # { anchor = "primary-yk"; key = "age1yubikey1..."; }
      # { anchor = "paper"; key = "age1..."; }
    ];
  };
  features = {
    # Set false on a personal machine to enable unfree tools (VS Code, Cursor, Claude Code, Android SDK, Zoom).
    distributable = true;
    enableTrading = false;
  };
}
