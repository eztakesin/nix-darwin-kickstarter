# Cobalt for Apple Silicon (`nix-darwin-kickstarter`)

A declarative macOS workstation for Apple Silicon Macs (`aarch64-darwin`), built with `nix-darwin`,
`home-manager` and Nix flakes. Intel Macs are not supported.

What you get is a configuration and three helper scripts. It is not a disk image: your Mac builds
the system from this repository and from the public Nix binary cache.

## Public defaults and your own settings

Everything tracked in this repository is the redistributable baseline. What is specific to one
machine stays in one git-ignored file.

| File | Tracked | Holds |
|---|---|---|
| [`macbook/my/public.nix`](macbook/my/public.nix) | yes | Neutral defaults: host `cobalt-darwin`, user `operator`, UTC, no signing key, no secret recipients, only free or redistributable software |
| [`macbook/my/example.private.nix`](macbook/my/example.private.nix) | yes | A template for the file below |
| `macbook/my/private.nix` | no (git-ignored) | Your host name, account, OpenPGP fingerprint, age recipients for `~/secrets`, SSH host blocks, and the opt-in switches |

`private.nix` is merged over `public.nix` key by key, so it only needs the values you change.

Two switches live under `features`:

- `distributable` (default `true`). Set it to `false` on your own machine to add software that may
  not be redistributed: VS Code, Cursor and Zoom from nixpkgs, and the Homebrew list below.
- `enableTrading` (default `false`). Imports the author's machine-local `home/trading.nix`; the
  tracked copy of that file is an empty stub. Leave it off.

## Configurations

| Name | Built from |
|---|---|
| `cobalt-darwin-dist` | `public.nix` only. Ignores `private.nix` even when it exists |
| `cobalt-darwin` | `public.nix` merged with `private.nix` |
| *your host name* | The same as `cobalt-darwin`, under the `hostName` you set in `private.nix` |

## Build and switch

Use the `path:` form of the flake reference. A plain `./macbook` is read as a git flake, and a git
flake does not see git-ignored files: your `private.nix` would be skipped without a warning and
you would build the public defaults instead.

```fish
# Build your configuration without switching, and see what a switch would change
fish scripts/preflight-rebuild.fish                    # target: this Mac's host name
fish scripts/preflight-rebuild.fish --target cobalt-darwin

# Switch
sudo darwin-rebuild switch --flake "path:$PWD/macbook#cobalt-darwin"
```

`preflight-rebuild.fish` needs no sudo and activates nothing. It reports which launchd agents and
daemons would be reloaded, whether the activation script or `/etc/nix/nix.conf` differ, and which
packages change version, then prints the two commands that switch to exactly the closure it
compared. `--committed-lock` builds against the `flake.lock` in `HEAD`, so a configuration change
can be switched without also taking an uncommitted package update. `--protect REGEX` refuses to
print the switch commands if a matching agent would be restarted.

The public baseline builds the same way:

```fish
nix build "path:$PWD/macbook#darwinConfigurations.cobalt-darwin-dist.system"
```

## What the configuration does to the Mac

- **Nix** ([`daemon.nix`](macbook/modules/darwin/daemon.nix)): signature checks on every
  substituted path, `root` as the only trusted user, flake inputs pinned in the system registry,
  weekly garbage collection, and a Linux builder VM for `aarch64-linux` and `x86_64-linux`.
- **Perimeter and privacy** ([`perimeter.nix`](macbook/modules/darwin/perimeter.nix)): the macOS
  application firewall blocks all incoming connections and runs in stealth mode; Touch ID for
  `sudo`; the screen locks without delay; guest login, personalised ads and Siri data sharing are
  off. With the firewall set this way, sharing services such as File Sharing and Screen Sharing,
  and any server you run locally, accept no incoming connections until you open it.
- **Applications** ([`app-integrity.nix`](macbook/modules/darwin/app-integrity.nix)): GUI apps from
  Nix are copied to the root-owned `/Applications/Nix Apps`. `verify-ide-integrity` runs at login,
  compares those bundles with the Nix store, checks code signatures, and writes
  `~/Library/Logs/verify-ide-integrity.log`.
- **npm** : `ignore-scripts=true` and `min-release-age=7` in `~/.npmrc`, and the same as
  environment variables for apps started from Finder or the Dock.
- **`tcc-reset-all`**: a command that clears privacy permissions. It never runs by itself. macOS
  asks again the next time each app needs a permission; there is no undo.

### Homebrew (only with `distributable = false`)

These are downloaded by your Mac from Homebrew and the vendors. They are not distributed with this
repository and not by anyone who gives you a copy of it.

- Formulae: `docker`, `colima`, `python`, `github-markdown-toc`
- Casks: `firefox@nightly`, `google-chrome@canary`, `tor-browser`, `discord@canary`,
  `microsoft-teams`, `gstreamer-runtime`, `obs`, `vlc`, `scribus`, `claude`, `copilot-cli`,
  `android-studio`, `protonvpn`, `tapmap`, and six font casks

## Undoing a protection

```fish
fish scripts/rollback-hardening.fish status          # what is in force (read-only)
fish scripts/rollback-hardening.fish firewall-open   # accept incoming connections again
fish scripts/rollback-hardening.fish previous        # back to the previous system generation
fish scripts/rollback-hardening.fish --help
```

Whatever the script loosens is put back by the next activation. To change something for good, edit
the module and rebuild.

## What has been tested

- 2026-12-30, macOS 27.4 on Apple Silicon: `cobalt-darwin-dist` and a private configuration both
  build. The private configuration is the author's daily system.
- `cobalt-darwin-dist` has been built but not yet activated on a clean Mac, and the first-time
  installation of nix-darwin from this repository has not been rehearsed.

## Repository checks

```fish
alejandra --check macbook --exclude macbook/pkgs/_sources   # generated by nvfetcher
python3 scripts/check-upstream-lines.py
```

The second command fails if a line of the repository's first commit reappears outside a short,
explicit list of single settings, or if an e-mail address, home directory, age recipient, OpenPGP
fingerprint or private SSH host block is added to a tracked file.

The packages defined in `macbook/pkgs/` (`agent-skills`, `noto-cjk-otf`, `sarasa-mono-sc`,
`xournalpp-app`) are not flake outputs. To build one on its own:

```fish
nix build "path:$PWD/macbook#darwinConfigurations.cobalt-darwin._module.specialArgs.my.pkgs.sarasa-mono-sc"
```

## Licence

MIT, see [`LICENSE`](LICENSE). The repository started from a public MIT template; its notice and
what remains of it are in [`THIRD-PARTY-NOTICES.md`](THIRD-PARTY-NOTICES.md).
