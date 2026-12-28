{
  lib,
  pkgs,
  my,
  ...
}: let
  # Wrap git so every commit/tag/merge/rebase records UTC (+0000) without exposing local timezone.
  utcGit = pkgs.symlinkJoin {
    name = "git-utc-${pkgs.git.version}";
    paths = [pkgs.git];
    nativeBuildInputs = [pkgs.makeBinaryWrapper];
    postBuild = ''
      wrapProgram $out/bin/git --set TZ UTC
    '';
    meta = pkgs.git.meta;
  };
  localInclude = (my.git or {}).localInclude or "";
  gpgId = (my.gpg or {}).personal or {};
  gpgFingerprint = gpgId.fingerprint or "";
in {
  # Remove any hand-written ~/.gitconfig before linking ~/.config/git/config.
  home.activation.removeExistingGitconfig = lib.hm.dag.entryBefore ["checkLinkTargets"] "rm -f ~/.gitconfig";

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

    includes = lib.optional (localInclude != "") {
      path = localInclude;
    };

    settings = {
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

      # Integrity & hardening against malicious external repositories.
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

      pager = {
        branch = "less --quit-if-one-screen";
        stash = "less --quit-if-one-screen";
      };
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

      alias = {
        br = "branch";
        cmt = "commit -m";
        ca = "commit" + " --amend -m";
        co = "checkout";
        cp = "cherry-pick";
        d = "diff";
        dc = "diff" + " --cached";
        dt = "difftool";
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
        update = "submodule update" + " --init --recursive";
        foreach = "submodule" + " foreach";
      };
    };
  };
}
