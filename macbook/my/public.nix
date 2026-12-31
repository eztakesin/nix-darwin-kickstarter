# Public redistributable workstation defaults for Apple Silicon macOS (cobalt-darwin).
# All personal values (hostname, username, GPG key fingerprint, YubiKey age recipients,
# and opt-in proprietary tools) belong exclusively in the git-ignored `./private.nix`.
{
  hostName = "cobalt-darwin";
  user = {
    username = "operator";
    fullName = "Operator";
    email = "operator@example.invalid";
    timeZone = "UTC";
  };
  gpg = {
    personal = {
      fingerprint = "";
      name = "Operator";
      email = "operator@example.invalid";
    };
  };
  git = {
    localInclude = "";
  };
  sops = {
    recipients = [];
  };
  ssh = {
    hosts = {};
  };
  features = {
    distributable = true;
    enableTrading = false;
  };
}
