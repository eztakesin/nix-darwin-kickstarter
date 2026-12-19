{pkgs, ...}: {
  # GitHub without a stored token (2026-12-19).
  #
  # Before: `gh auth login` kept a broad OAuth token (repo, read:org, gist,
  # workflow: every repository the account can reach) in the login keychain,
  # readable by any same-user process without the YubiKey, and gh doubled as
  # git's credential helper, so every https push used it.
  #
  # Now:
  #   - git reaches GitHub over SSH with the YubiKey FIDO2 key (ssh.nix
  #     "github.com") for the remotes listed in a machine-local include
  #     (git.nix): no token for git at all, one touch per fetch/push. git has
  #     no credential helper either (git.nix, credential.helper);
  #   - gh gets a fine-grained token from the sops store for each call (the
  #     fish function below, one touch), limited to the repositories and
  #     permissions it needs.
  #
  # Where that token is while gh runs, exactly: in the environment of the gh
  # process (GH_TOKEN) and of every program gh starts that the function below
  # does not wrap: git and its hooks (`gh pr checkout`, `gh pr create`,
  # `gh repo clone`, `gh repo sync`), gh extensions and `!` aliases. Any
  # process of this user can read the environment of a running process, so the
  # token is readable for as long as gh runs: seconds for most commands,
  # minutes for `gh run watch` or `gh pr checks --watch`. gh has no way to take
  # a token on standard input without storing it, so the environment is the
  # only way to use gh without a stored login. What limits the damage is the
  # token itself: fine-grained, few repositories, few permissions, short life.
  # The editor and the pager do NOT get it when the environment names them
  # (GH_EDITOR, GIT_EDITOR, VISUAL or EDITOR; GH_PAGER or PAGER): the function
  # starts them through `env -u GH_TOKEN`. An editor that gh picks by itself
  # because none is named still inherits the token. To keep it away from git as
  # well, use git itself for clone, fetch and checkout (it needs no token), and
  # `gh pr create --fill` or `--body-file -` where no editor is wanted.
  #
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
      # No token for what needs none. Tab completion calls `gh __complete ...`
      # with its error output thrown away: through this function that was a
      # YubiKey prompt nobody could see, and a shell that hung until the key
      # was touched. Help and the version need no token either.
      if test (count $argv) -eq 0; or contains -- "$argv[1]" __complete __completeNoDesc completion help version --version; or contains -- --help $argv; or contains -- -h $argv
          command gh $argv
          return
      end
      set -l token (secret-show gh-pat | string collect)
      # The status of secret-show itself: after `set x (a | b)` fish reports b.
      set -l st $pipestatus
      if test "$st[1]" != 0; or test -z "$token"
          echo "gh: no token (secret-show gh-pat failed)" >&2
          return 1
      end
      if not string match -qr '\A\S+\z' -- "$token"
          echo "gh: the stored token is not one word; store it again (cd ~/secrets; secret-save gh-pat)" >&2
          return 1
      end
      # The editor and the pager gh may start are long-lived and load other
      # people's code (plug-ins, language servers); they are started without
      # the token. gh takes GH_EDITOR before GIT_EDITOR, VISUAL and EDITOR, and
      # GH_PAGER before PAGER, and splits the value like a shell would.
      set -l editor "$GH_EDITOR"
      test -n "$editor"; or set editor "$GIT_EDITOR"
      test -n "$editor"; or set editor "$VISUAL"
      test -n "$editor"; or set editor "$EDITOR"
      set -l pager "$GH_PAGER"
      test -n "$pager"; or set pager "$PAGER"
      set -l strip /usr/bin/env -u GH_TOKEN
      if test -n "$editor"; and test -n "$pager"
          GH_TOKEN=$token GH_EDITOR="$strip $editor" GH_PAGER="$strip $pager" command gh $argv
      else if test -n "$editor"
          GH_TOKEN=$token GH_EDITOR="$strip $editor" command gh $argv
      else if test -n "$pager"
          GH_TOKEN=$token GH_PAGER="$strip $pager" command gh $argv
      else
          GH_TOKEN=$token command gh $argv
      end
    '';
  };
}
