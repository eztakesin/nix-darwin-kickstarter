#!/usr/bin/env fish
# rollback-hardening.fish — look at, loosen, and restore the protections this configuration
# installs, one at a time, without editing the configuration.
#
# Everything this script loosens is put back by the next activation (`darwin-rebuild switch`, or
# `restore` below), because nix-darwin applies the declared state again. To make a change
# permanent, edit the module and rebuild instead.
#
# Usage
#   fish scripts/rollback-hardening.fish <command>
#
#   status                 what is in force right now (read-only, no sudo)
#   firewall-open          stop blocking all incoming connections        (sudo)
#   firewall-close         block all incoming connections again          (sudo)
#   npm-env-off            remove the npm/pnpm variables from the GUI session and unload their agent
#   npm-env-on             load that agent again
#   ide-check-off          unload the login integrity check
#   ide-check-on           load it again
#   generations            list system generations
#   previous               switch to the previous system generation      (sudo)
#   generation <N>         switch to system generation N                 (sudo)
#   restore                re-apply the running generation's declared state (sudo)
#
# Not covered here, on purpose: `tcc-reset-all` clears privacy permissions and cannot be undone by
# a script — macOS asks again the next time each app needs one. It only runs when you call it.

set -l fw /usr/libexec/ApplicationFirewall/socketfilterfw
set -l npm_label org.nix-darwin.npm-hardening-env
set -l ide_label org.nix-darwin.verify-ide-integrity
set -l npm_vars NPM_CONFIG_IGNORE_SCRIPTS NPM_CONFIG_MIN_RELEASE_AGE NPM_CONFIG_AUDIT PNPM_CONFIG_IGNORE_SCRIPTS
set -l domain gui/(command id -u)

function __rb_agent_state --argument-names domain label
    if command launchctl print $domain/$label >/dev/null 2>&1
        echo loaded
    else
        echo "not loaded"
    end
end

function __rb_agent_off --argument-names domain label
    command launchctl bootout $domain/$label 2>/dev/null
    echo "$label: "(__rb_agent_state $domain $label)
end

function __rb_agent_on --argument-names domain label
    set -l plist $HOME/Library/LaunchAgents/$label.plist
    if not test -f $plist
        echo "$plist is missing; run `restore` or rebuild" >&2
        return 1
    end
    command launchctl bootstrap $domain $plist 2>/dev/null
    echo "$label: "(__rb_agent_state $domain $label)
end

switch "$argv[1]"
    case status
        echo "== firewall =="
        $fw --getglobalstate --getblockall --getstealthmode 2>&1 | command sed 's/^/  /'
        echo "== launchd agents =="
        echo "  $npm_label: "(__rb_agent_state $domain $npm_label)
        echo "  $ide_label: "(__rb_agent_state $domain $ide_label)
        echo "== npm variables in the GUI session =="
        for v in $npm_vars
            set -l val (command launchctl getenv $v)
            test -n "$val"; or set val "<unset>"
            printf '  %-28s = %s\n' $v $val
        end
        echo "== ~/.npmrc =="
        if test -f $HOME/.npmrc
            command sed 's/^/  /' $HOME/.npmrc
        else
            echo "  (none)"
        end
        echo "== system =="
        echo "  running: "(path resolve /run/current-system)
        echo "  macOS:   "(command sw_vers -productVersion)" ("(command sw_vers -buildVersion)")"

    case firewall-open
        sudo $fw --setblockall off
        and $fw --getblockall

    case firewall-close
        sudo $fw --setblockall on
        and $fw --getblockall

    case npm-env-off
        __rb_agent_off $domain $npm_label
        for v in $npm_vars
            command launchctl unsetenv $v
        end
        echo "GUI apps started from now on get no npm/pnpm variables from launchd."
        echo "Terminals still read ~/.npmrc and the shell's session variables until a rebuild."

    case npm-env-on
        __rb_agent_on $domain $npm_label

    case ide-check-off
        __rb_agent_off $domain $ide_label

    case ide-check-on
        __rb_agent_on $domain $ide_label

    case generations
        sudo darwin-rebuild --list-generations

    case previous
        sudo darwin-rebuild --rollback

    case generation
        if not string match -qr '^[0-9]+$' -- "$argv[2]"
            echo "usage: rollback-hardening.fish generation <N>" >&2
            exit 2
        end
        sudo darwin-rebuild --switch-generation $argv[2]

    case restore
        sudo /run/current-system/activate

    case '' -h --help
        command sed -n '2,26p' (status filename) | command sed 's/^# \{0,1\}//'

    case '*'
        echo "unknown command: $argv[1]" >&2
        command sed -n '10,24p' (status filename) | command sed 's/^# \{0,1\}//' >&2
        exit 2
end
