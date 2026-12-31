{
  lib,
  pkgs,
  my,
  ...
}: let
  # Wrap git so every commit/tag/merge/rebase records UTC (+0000) without exposing local timezone.
  #
  # Wrapping the package (rather than a shell alias/function) covers all
  # callers: fish/bash, lazygit, neovim/fugitive, GUI editors, scripts,
  # git aliases (`git cmt`/`git ca`), and `git -C ... commit`.
  # `makeBinaryWrapper` avoids /bin/sh startup overhead on frequent status
  # calls. `--set TZ UTC` pins UTC unconditionally even if a parent process
  # exports TZ; OpenPGP signatures store UTC epoch seconds (RFC 4880), so
  # `commit.gpgSign` is unaffected.
  utcGit = pkgs.symlinkJoin {
    name = "git-utc-${pkgs.git.version}";
    paths = [pkgs.git];
    nativeBuildInputs = [pkgs.makeBinaryWrapper];
    postBuild = ''
      wrapProgram $out/bin/git --set TZ UTC
    '';
    # home-manager's programs.git calls `lib.getExe cfg.package`, which reads
    # `meta.mainProgram` (not propagated by symlinkJoin automatically).
    meta = pkgs.git.meta;
  };
  localInclude = (my.git or {}).localInclude or "";
  gpgId = (my.gpg or {}).personal or {};
  gpgFingerprint = gpgId.fingerprint or "";
in {
  # Remove any hand-written ~/.gitconfig before linking ~/.config/git/config.
  home.activation.removeExistingGitconfig = lib.hm.dag.entryBefore ["checkLinkTargets"] "rm -f ~/.gitconfig";

  # Syntax-highlighting pager for git (moved out of programs.git.delta,
  # which home-manager renamed to this top-level option)
  programs.delta = {
    enable = true;
    enableGitIntegration = true;
  };

  programs.git = {
    enable = true;
    package = utcGit;
    lfs.enable = true;

    ignores = [
      "*~"
      "*.swp"
      "\\#*\\#"
      ".\\#*"
      ".vim/coc-settings.json"
      ".vscode"
      ".envrc"
    ];

    # Machine-local git settings that do not belong in a public repository:
    # which remotes are rewritten from https to SSH (`url.<base>.insteadOf`),
    # so that git reaches them with the YubiKey FIDO2 key (ssh.nix
    # "github.com") and keeps no token for them; and which folders are
    # committed under another identity. Same idea as the include in
    # ssh.nix. The file is not tracked (listed in .git/info/exclude of this
    # checkout) and is created by hand, mode 0600. git skips an include that
    # does not exist, so a fresh clone evaluates and works without it; the
    # remotes then simply stay on https.
    includes = lib.optional (localInclude != "") {
      path = localInclude;
    };

    settings = {
      # User & signing — personal identity, unless the include above names
      # another one for the folder.
      # Email must match a UID on the GPG key AND a verified email on
      # the GitHub account, otherwise GitHub marks commits Unverified
      # even though the signature is real.
      user = {
        name = gpgId.name or my.user.fullName;
        email = gpgId.email or my.user.email;
        signingKey = gpgFingerprint;
      };
      commit = {
        gpgSign = gpgFingerprint != "";
      };
      tag = {
        gpgSign = gpgFingerprint != "";
      };

      # Security hardening against malicious external / interview repos:
      # - transfer/fetch/receive.fsckObjects verify object integrity and reject
      #   malformed or exploitative Git objects during transfer. Caveat: a few
      #   legacy third-party repos with malformed commits may fail `git clone`;
      #   if a known-safe repo trips fsck, override per-command via
      #   `git -c fetch.fsckObjects=false clone ...` or targeted `fsck.<msg>=ignore`.
      # - protocol.file.allow = "user" blocks silent `file://` submodule exfiltration.
      # - core.fsmonitor = false keeps global fsmonitor off (still inspect `.git/config`
      #   on untrusted repos because per-repo config overrides global settings).
      core = {
        fsmonitor = false;
      };
      transfer = {
        fsckObjects = true;
      };
      fetch = {
        fsckObjects = true;
      };
      receive = {
        fsckObjects = true;
      };
      protocol.file = {
        allow = "user";
      };

      # No credential helper at all. The git that Nix ships sets
      # `credential.helper = osxkeychain` in its own system-level
      # etc/gitconfig; an empty value here clears the helpers inherited from
      # lower-priority files (git-config(1), credential.helper). Without it a
      # token pasted once at an https password prompt would be stored in the
      # login keychain without a question, and any process of this user could
      # read it back with `git credential-osxkeychain get`, no YubiKey
      # involved. With it git asks every time and stores nothing; the remotes
      # that matter go over SSH anyway (the local include above, gh.nix).
      credential = {
        helper = "";
      };
      pull = {
        ff = "only";
      };
      rebase = {
        autoSquash = true;
        abbreviateCommands = true;
      };

      # NOT diff.external = difft: that would route ALL `git diff` output
      # through difftastic, bypassing delta (programs.delta above owns the
      # everyday diff/log/show/blame rendering). difftastic stays available
      # on demand via `git dft` (alias below).
      difftool = {
        difftastic.cmd = "${pkgs.difftastic}/bin/difft \"$LOCAL\" \"$REMOTE\"";
        prompt = false;
      };
      diff = {
        tool = "nvimdiff";
      };
      merge = {
        tool = "nvimdiff";
        conflictstyle = "zdiff3";
      };
      mergetool = {
        prompt = false;
      };
      rerere = {
        enabled = true;
      };

      # No core.pager here: delta's enableGitIntegration already sets the
      # per-command pagers (diff/log/show/blame) and the interactive diff
      # filter; everything else falls back to git's default (less).
      pager = {
        branch = "less --quit-if-one-screen";
        stash = "less --quit-if-one-screen";
      };
      # Keeps ref names in the log buffer of vim-fugitive (tpope/vim-fugitive#1965).
      log = {
        decorate = true;
      };
      stash = {
        showPatch = true;
      };
      init = {
        defaultBranch = "main";
      };
      push = {
        autoSetupRemote = true;
      };
      advice = {
        detachedHead = false;
      };

      # NOTE: the section must be `alias` (singular) — git ignores an
      # `[aliases]` section entirely.
      alias = {
        br = "branch";
        cmt = "commit -m";
        ca = "commit --amend -m";
        co = "checkout";
        cp = "cherry-pick";
        d = "diff";
        dc = "diff --cached";
        dt = "difftool";
        # structural (AST-aware) diff via difftastic, on demand
        dft = "difftool --tool difftastic";
        ls = builtins.concatStringsSep " " [
          "log"
          ''--pretty=format:"%C(yellow)%h%Cred%d\\ %Creset%s%Cblue\\ [%cn]"''
          "--decorate"
        ];
        ll = builtins.concatStringsSep " " [
          "log"
          ''--pretty=format:"%C(yellow)%h%Cred%d\\ %Creset%s%Cblue\\ [%cn]"''
          "--decorate --numstat"
        ];
        mt = "mergetool";
        st = "status";
        sub = "submodule";
        update = "submodule update --init --recursive";
        foreach = "submodule foreach";
      };
    };
  };
}
