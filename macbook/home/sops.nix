{
  config,
  lib,
  my,
  ...
}: let
  ageKeyDir = "${config.home.homeDirectory}/.config/sops/age";
  recipients = (my.sops or {}).recipients or [];
in {
  home.sessionVariables.SOPS_AGE_KEY_FILE = "${ageKeyDir}/keys.txt";

  # Ensure ~/.config/sops/age exists with strict 0700 permissions without shipping
  # hardware-specific identity stubs in the public configuration.
  home.activation.sopsAgeKeyDir = lib.hm.dag.entryAfter ["writeBoundary"] ''
    mkdir -p "${ageKeyDir}"
    chmod 700 "${ageKeyDir}"
  '';

  home.file."secrets/.sops.yaml" = lib.mkIf (recipients != []) {
    text =
      "keys:\n"
      + lib.concatMapStrings (r: "  - &${r.anchor} ${r.key}\n") recipients
      + "\ncreation_rules:\n  - path_regex: .*\\.yaml$\n    key_groups:\n      - age:\n"
      + lib.concatMapStrings (r: "          - *${r.anchor}\n") recipients;
  };
}
