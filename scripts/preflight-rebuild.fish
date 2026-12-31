#!/usr/bin/env fish
# preflight-rebuild.fish — build the next system WITHOUT switching to it, and report exactly what a
# switch would change on this Mac: which launchd agents and daemons would be reloaded, whether the
# activation script or /etc/nix/nix.conf differ, and which packages change version.
#
# Nothing here needs sudo and nothing is activated. The last lines print the commands that switch
# to the closure that was just compared — that exact store path, not a fresh evaluation.
#
# Why this exists
#   - The local configuration lives in the git-ignored macbook/my/private.nix. A plain
#     `--flake ./macbook#name` is a git flake and does not see ignored files, so the build must
#     use the `path:` form. This script always does.
#   - home-manager restarts a launchd agent only when its plist changed. The plists in
#     ~/Library/LaunchAgents are regular files (not symlinks), so "the link target is the same"
#     proves nothing; the contents have to be compared. This script compares them.
#
# Usage
#   fish scripts/preflight-rebuild.fish [--target NAME] [--committed-lock] [--protect REGEX]
#
#   --target NAME       darwinConfiguration to build (default: this Mac's local host name)
#   --committed-lock    build against the flake.lock in HEAD, ignoring an uncommitted lock update
#                       in the working tree (to switch a configuration change without also
#                       taking every package update in the same step)
#   --protect REGEX     agent labels that must not change (for example 'trading-'); if one of them
#                       would be restarted or removed the script exits 3 and prints no switch command

set -l repo (path resolve (status dirname)/..)
set -l flake "path:$repo/macbook"

argparse h/help 't/target=' committed-lock 'p/protect=' -- $argv
or exit 2
if set -q _flag_help
    command sed -n '2,25p' (status filename) | command sed 's/^# \{0,1\}//'
    exit 0
end

set -l target $_flag_target
if test -z "$target"
    set target (command scutil --get LocalHostName 2>/dev/null)
    test -n "$target"; or set target (command hostname -s)
end

set -l lockflags --no-write-lock-file
set -l tmpdir
if set -q _flag_committed_lock
    # Resolved: on macOS mktemp answers under /var, a symlink, and Nix refuses lock paths through one.
    set tmpdir (path resolve (command mktemp -d))
    command git -C $repo show HEAD:macbook/flake.lock >$tmpdir/flake.lock
    or begin
        echo "cannot read macbook/flake.lock from HEAD" >&2
        command rm -rf $tmpdir
        exit 1
    end
    set -a lockflags --reference-lock-file $tmpdir/flake.lock
    echo "lock file: the one committed in HEAD (an uncommitted flake.lock change is ignored)"
else
    echo "lock file: macbook/flake.lock in the working tree"
end

function __preflight_cleanup --inherit-variable tmpdir
    test -n "$tmpdir"; and command rm -rf $tmpdir
end

set -l names (nix eval --raw $lockflags "$flake#darwinConfigurations" --apply 'x: builtins.concatStringsSep " " (builtins.attrNames x)' | string split ' ')
if not contains -- $target $names
    echo "no darwinConfiguration named '$target' (available: $names)" >&2
    echo "the host name comes from macbook/my/private.nix; pass --target to choose another" >&2
    __preflight_cleanup
    exit 1
end

echo "building $flake#$target (not switching) ..."
set -l candidate (nix build "$flake#darwinConfigurations.$target.system" $lockflags --no-link --print-out-paths)
or begin
    echo "build failed; nothing was changed" >&2
    __preflight_cleanup
    exit 1
end
__preflight_cleanup

set -l running (path resolve /run/current-system)
echo
echo "running  : $running"
echo "candidate: $candidate"
if test "$running" = "$candidate"
    echo
    echo "the candidate IS the running system: a switch would change nothing"
    exit 0
end

function __preflight_json_field --argument-names file key
    command sed -n 's/.*"'$key'": *"\([^"]*\)".*/\1/p' $file 2>/dev/null
end
echo
echo "nixpkgs  : running "(__preflight_json_field $running/darwin-version.json nixpkgsRevision | string sub -l 12)"  candidate "(__preflight_json_field $candidate/darwin-version.json nixpkgsRevision | string sub -l 12)

# Compare one directory of candidate plists with what is installed. Prints one line per agent and
# sets the global list __preflight_touched to the labels that would be reloaded or removed.
set -g __preflight_touched
function __preflight_compare_plists --argument-names title newdir installed olddir
    echo
    echo "== $title =="
    set -l any 0
    if test -d "$newdir"
        for f in $newdir/*.plist
            test -e "$f"; or continue
            set any 1
            set -l name (path basename $f)
            if not test -e "$installed/$name"
                echo "  NEW        $name"
            else if command cmp -s $f "$installed/$name"
                echo "  identical  $name"
            else
                echo "  CHANGED    $name   (will be reloaded)"
                set -a __preflight_touched $name
            end
        end
    end
    if test -d "$olddir"
        for f in $olddir/*.plist
            test -e "$f"; or continue
            set -l name (path basename $f)
            if not test -e "$newdir/$name"
                echo "  REMOVED    $name   (will be stopped)"
                set -a __preflight_touched $name
                set any 1
            end
        end
    end
    test $any -eq 1; or echo "  (none)"
end

set -l new_hm (command nix-store -qR $candidate | command grep -E -- '-home-manager-generation$' | command head -1)
set -l old_hm (command nix-store -qR $running | command grep -E -- '-home-manager-generation$' | command head -1)
__preflight_compare_plists "home-manager launchd agents (~/Library/LaunchAgents)" "$new_hm/LaunchAgents" $HOME/Library/LaunchAgents "$old_hm/LaunchAgents"
__preflight_compare_plists "nix-darwin user agents (~/Library/LaunchAgents)" $candidate/user/Library/LaunchAgents $HOME/Library/LaunchAgents $running/user/Library/LaunchAgents
__preflight_compare_plists "nix-darwin daemons (/Library/LaunchDaemons)" $candidate/Library/LaunchDaemons /Library/LaunchDaemons $running/Library/LaunchDaemons

# Store hashes differ on every build; compare the scripts with the hashes blanked out. Regular
# temporary files rather than `psub`: the script is larger than a pipe buffer.
set -l work (command mktemp -d)
command sed -E 's#/nix/store/[a-z0-9]{32}-#/nix/store/HASH-#g' $running/activate >$work/running.activate
command sed -E 's#/nix/store/[a-z0-9]{32}-#/nix/store/HASH-#g' $candidate/activate >$work/candidate.activate

echo
echo "== activation script (store hashes ignored) =="
set -l act (command diff $work/running.activate $work/candidate.activate)
command rm -rf $work
if test (count $act) -eq 0
    echo "  identical"
else
    echo "  "(count $act)" differing lines:"
    printf '  %s\n' $act | command head -40
end

echo
echo "== /etc/nix/nix.conf =="
set -l conf (command diff $running/etc/nix/nix.conf $candidate/etc/nix/nix.conf)
if test (count $conf) -eq 0
    echo "  identical"
else
    printf '  %s\n' $conf
end

echo
echo "== package changes (nix store diff-closures) =="
set -l pk (nix store diff-closures $running $candidate 2>/dev/null)
if test (count $pk) -eq 0
    echo "  none"
else
    printf '  %s\n' $pk | command head -60
    test (count $pk) -gt 60; and echo "  ... "(math (count $pk) - 60)" more"
end

if set -q _flag_protect
    set -l hit (string match -r -- ".*$_flag_protect.*" $__preflight_touched)
    if test (count $hit) -gt 0
        echo
        echo "STOP: protected agents would be reloaded or removed:" >&2
        printf '  %s\n' $hit >&2
        echo "no switch command printed" >&2
        exit 3
    end
    echo
    echo "protected agents matching '$_flag_protect': untouched"
end

echo
echo "to switch to exactly this closure (asks for sudo):"
echo "  sudo nix-env --profile /nix/var/nix/profiles/system --set $candidate"
echo "  sudo $candidate/activate"
echo "to go back afterwards:"
echo "  sudo nix-env --profile /nix/var/nix/profiles/system --set $running"
echo "  sudo $running/activate"
