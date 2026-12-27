{
  # GPG identities. Each entry corresponds to one YubiKey.
  # Verify with: gpg --card-status (while that YubiKey is plugged in)
  gpg = {
    personal = {
      fingerprint = "D16DB211ADB752E5EE2B083EA66908491A30509A";
      name = "eztakesin";
      email = "qwquq@proton.me";
    };

    # Any other identity of this machine is local and stays out of this public
    # repository: see the include of git-local.inc in home/git.nix.
  };
}
