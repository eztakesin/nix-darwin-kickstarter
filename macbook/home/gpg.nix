{
  config,
  pkgs,
  lib,
  my,
  ...
}: let
  # Empty in the public defaults (my/public.nix); a machine sets it in my/private.nix.
  fingerprint = ((my.gpg or {}).personal or {}).fingerprint or "";
  hasKey = fingerprint != "";
in {
  programs.gpg = {
    enable = true;

    # ~/.gnupg/gpg.conf — hardened defaults from drduh/YubiKey-Guide,
    # with deviations annotated below.
    settings =
      # Identity (only when this machine names a key; an empty `default-key` line is an error to gpg)
      lib.optionalAttrs hasKey {default-key = fingerprint;}
      // {
        # Algorithm preferences
        personal-cipher-preferences = "AES256 AES192 AES";
        personal-digest-preferences = "SHA512 SHA384 SHA256";
        personal-compress-preferences = "ZLIB BZIP2 ZIP Uncompressed";
        default-preference-list = "SHA512 SHA384 SHA256 AES256 AES192 AES ZLIB BZIP2 ZIP Uncompressed";
        cert-digest-algo = "SHA512";
        s2k-digest-algo = "SHA512";
        s2k-cipher-algo = "AES256";

        # Output / display
        charset = "utf-8";
        no-comments = true;
        no-emit-version = true;
        no-greeting = true;
        keyid-format = "0xlong";
        list-options = "show-uid-validity";
        verify-options = "show-uid-validity";
        with-fingerprint = true;
        armor = true;

        # Security
        require-cross-certification = true;
        no-symkey-cache = true;
        use-agent = true;
        # require-secmem — drduh enables this. Omitted: gpg on macOS often
        # cannot mlock and would then refuse to run.
        # throw-keyids — drduh enables this for recipient anonymity. Omitted
        # because it breaks Mailvelope and forces every key to be tried for
        # every decrypt. Re-enable if your threat model needs it.

        # Keyserver
        keyserver = "hkps://keys.openpgp.org";
      };

    # ~/.gnupg/scdaemon.conf — talks to the smartcard.
    scdaemonSettings = {
      # Share the reader with macOS's PCSC stack instead of grabbing it
      # exclusively. Lets `sc-auth`, Safari client certs, etc. coexist.
      pcsc-shared = true;

      # Skip scdaemon's internal CCID driver and use the macOS native PCSC
      # framework instead. Recommended on macOS — without this, GnuPG often
      # keeps prompting "insert your YubiKey" even when it's already plugged
      # in, because the internal CCID driver loses the device after macOS
      # has already claimed it.
      disable-ccid = true;
    };
  };

  # ~/.gnupg/gpg-agent.conf — written manually because services.gpg-agent
  # in home-manager is Linux/launchd-flavored; writing the file is portable.
  #
  # SSH now uses YubiKey FIDO2 keys directly (home/ssh.nix), so gpg-agent is
  # scoped strictly to OpenPGP signing and encryption (no enable-ssh-support).
  #
  # After `darwin-rebuild switch`, reload the agent with:
  #   gpgconf --kill gpg-agent
  home.file.".gnupg/gpg-agent.conf".text = ''
    # Managed by home-manager (home/gpg.nix)

    # Never allow pinentry-mac to save or read passphrases in macOS Keychain
    # (`svce="GnuPG"`). Closes silent same-user passphrase/unlock abuse via
    # gpg-agent / pinentry-mac.
    no-allow-external-cache

    # Short PIN cache lifetimes (seconds): 1 min idle, 5 min max.
    # NOTE: These TTLs only govern gpg-agent's host-side cache; they do NOT
    # control the YubiKey OpenPGP card's own on-card PIN verification state
    # while the card stays powered. Keep `Require PIN for signature: Always`
    # and per-key `Touch policy: On/Fixed` enabled on the YubiKey itself.
    default-cache-ttl 60
    max-cache-ttl 300

    # Native macOS pinentry GUI. Pulled from the Nix store.
    pinentry-program ${pkgs.pinentry_mac}/Applications/pinentry-mac.app/Contents/MacOS/pinentry-mac
  '';

  # `pinentry_mac` moved to `environment.systemPackages` (modules/darwin/app-integrity.nix) so
  # `/Applications/Nix Apps/pinentry-mac.app` is root-owned and read-only (Layer 2);
  # `gpg-agent.conf` above references the immutable `/nix/store` binary directly.

  # Export GPG_TTY and ensure gpg-agent knows the current tty so pinentry-curses
  # can render over plain SSH if pinentry-mac is unavailable. Do NOT export
  # SSH_AUTH_SOCK to gpg-agent (SSH uses FIDO2 keys directly).
  programs.fish.interactiveShellInit = lib.mkAfter ''
    set -gx GPG_TTY (tty)
    ${pkgs.gnupg}/bin/gpgconf --launch gpg-agent
    ${pkgs.gnupg}/bin/gpg-connect-agent updatestartuptty /bye >/dev/null
  '';

  # Quick file encrypt/decrypt helpers, fish port of drduh's bash functions.
  # The recipient is hardcoded to your own fingerprint at build time, so the
  # functions Just Work without needing $KEYID in the environment. When this
  # machine has a second identity (~/Workspace/.gitconfig, in no repository),
  # its key opens the file as well; the file does not tell whose key that is.
  # Your own key comes last because gpg tries the last one first: one touch.
  programs.fish.functions = {
    secret = {
      description = "Encrypt a file for yourself with gpg, write <file>.<ts>.enc";
      body = ''
        if test (count $argv) -lt 1
            echo "usage: secret <file>" >&2
            return 1
        end
        set -l in $argv[1]
        if not test -f "$in"
            echo "secret: '$in' is not a regular file" >&2
            return 1
        end
        set -l out "$in".(date +%s).enc
        set -l second --hidden-recipient=(git config --file ~/Workspace/.gitconfig user.signingKey 2>/dev/null)
        gpg --encrypt --armor --output $out $second -r ${fingerprint} -- $in
        and echo "$in -> $out"
      '';
    };

    reveal = {
      description = "Decrypt a <file>.<ts>.enc produced by `secret`";
      body = ''
        if test (count $argv) -lt 1
            echo "usage: reveal <file.<ts>.enc>" >&2
            return 1
        end
        set -l in $argv[1]
        set -l out (string replace -r '\.\d+\.enc$' "" -- $in)
        if test "$in" = "$out"
            echo "reveal: '$in' does not look like a secret-encoded file" >&2
            return 1
        end
        gpg --decrypt --output $out -- $in
        and echo "$in -> $out"
      '';
    };

    yk-swap = {
      description = "After physically swapping YubiKeys, force gpg to re-detect";
      body = ''
        gpgconf --kill scdaemon
        gpg --card-status
      '';
    };
  };
}
