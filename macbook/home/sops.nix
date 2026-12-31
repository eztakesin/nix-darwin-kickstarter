{
  config,
  lib,
  my,
  ...
}: let
  ageKeyDir = "${config.home.homeDirectory}/.config/sops/age";

  # Recipients come from the git-ignored my/private.nix (`sops.recipients`): a list of
  # { anchor, key, comment ? "" }. Only PUBLIC key material is involved, but which keys a machine
  # trusts is that machine's business, so none of it is written in this public file.
  recipients = (my.sops or {}).recipients or [];

  recipientLines =
    lib.concatMapStrings (
      r:
        lib.optionalString ((r.comment or "") != "") "  # ${r.comment}\n"
        + "  - &${r.anchor} ${r.key}\n"
    )
    recipients;

  anchorLines = lib.concatMapStrings (r: "          - *${r.anchor}\n") recipients;
in {
  # sops + age + YubiKey secret workflow — see manuals/sops-mnemonic.md.
  # The `secret-save` / `secret-show` helpers live in fish.nix (they are fish functions);
  # the CLI tools (sops / age / age-plugin-yubikey) are in modules/darwin/app-integrity.nix.

  # Where sops looks for age identities. keys.txt holds the YubiKey identity STUB (card metadata,
  # regenerable with `age-plugin-yubikey --identity`) — deliberately NOT managed by home-manager:
  # this repository is public and the stub carries the card serial.
  home.sessionVariables.SOPS_AGE_KEY_FILE = "${ageKeyDir}/keys.txt";

  # Only guarantee the directory exists (owner-only 0700), so the one-time manual append
  # (`age-plugin-yubikey --identity >> $SOPS_AGE_KEY_FILE`) never trips over a missing path.
  #
  # MANDATORY YubiKey PIV policy when generating or replacing a hardware recipient:
  #   age-plugin-yubikey --generate --slot <N> --pin-policy once --touch-policy always
  # Never use `--touch-policy never`: the ciphertexts in ~/secrets/ and in the login Keychain
  # (`*-sops` items) are readable by any process running as the same user, so the physical touch
  # on every decrypt is the boundary that keeps the secrets safe while the key is plugged in.
  #
  # KEY ROTATION: `sops updatekeys` only re-wraps the existing data key for the new recipient list;
  # it does NOT make a new data key. After removing or replacing a compromised recipient, run
  # `sops rotate -i <file>` AND change the secret values themselves if an old ciphertext could
  # have been copied.
  home.activation.sopsAgeKeyDir = lib.hm.dag.entryAfter ["writeBoundary"] ''
    mkdir -p "${ageKeyDir}"
    chmod 700 "${ageKeyDir}"
  '';

  # ~/secrets/.sops.yaml — encryption rules for the personal sops files. The ciphertexts themselves
  # deliberately stay OUT of git: publishing a wallet mnemonic's ciphertext forever is a bet that
  # its cryptography never breaks. Workflow and rationale: manuals/sops-mnemonic.md.
  home.file."secrets/.sops.yaml" = lib.mkIf (recipients != []) {
    text =
      "keys:\n"
      + recipientLines
      + "\n"
      + "creation_rules:\n"
      + "  - path_regex: .*\\.yaml$\n"
      + "    key_groups:\n"
      + "      # single key_group = any-of (any one key decrypts alone).\n"
      + "      # Never split into two groups: that becomes an all-of\n"
      + "      # threshold — an inverted single point of failure.\n"
      + "      - age:\n"
      + anchorLines;
  };
}
