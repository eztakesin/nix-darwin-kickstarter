# Nix daemon policy, pinned flake registry, weekly GC, and Apple Virtualization.framework
# Linux builder VM (`aarch64-linux` + Rosetta `x86_64-linux` with EL2 KVM).
{
  lib,
  pkgs,
  inputs,
  ...
}: let
  pinRegistry = lib.mapAttrs (_: flk: {flake = flk;}) (
    lib.filterAttrs (k: _: k != "self") inputs
  );
  # Only the EXTRA cache goes here. nix-darwin appends cache.nixos.org and its signing key to both
  # lists by itself; naming them again writes each twice into /etc/nix/nix.conf.
  extraCacheUrls = ["https://nix-community.cachix.org"];
  extraCacheKeys = ["nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="];
in {
  nix = {
    enable = true;
    # Deliberately tracking the newest Nix release; fall back to the
    # default `pkgs.nix` (stable) if a fresh release misbehaves.
    package = pkgs.nixVersions.latest;
    # Flake-only workflow — no nix-channel machinery.
    channel.enable = false;

    settings = {
      experimental-features = "nix-command flakes";
      # Kept off on purpose: NixOS/nix#7273.
      auto-optimise-store = false;
      builders-use-substitutes = true;
      # Keep signature verification on. Any account in `trusted-users` is
      # root-equivalent via nix-daemon (unsigned store uploads / post-build-hook),
      # so restrict it to root (matching nixos-config/modules/nixos/nix-settings.nix).
      # Trade-off: non-root users can no longer add extra binary caches via a flake's
      # `nixConfig` (and may see a one-time confirmation prompt); caches already listed
      # in system `substituters` below (cache.nixos.org, nix-community.cachix.org)
      # remain usable by regular users. `sudo darwin-rebuild switch` runs as root;
      # when actively using `linux-builder`, run builds under `sudo` or temporarily
      # re-add the user while enabled.
      require-sigs = true;
      allowed-users = ["*"];
      trusted-users = lib.mkForce ["root"];
      substituters = extraCacheUrls;
      trusted-public-keys = extraCacheKeys;
      # Never consult the online global flake registry.
      flake-registry = "";
      # Fail fast on flaky links (Starlink) instead of hanging.
      connect-timeout = 10;
      download-attempts = 3;
      stalled-download-timeout = 10;
      # Pure-eval contexts resolve <nixpkgs> to the pinned input too
      # (companion to nixPath below).
      nix-path = "nixpkgs=${inputs.nixpkgs}";
    };

    # Register EVERY flake input in the system registry (self excluded):
    # `nix shell nixpkgs#foo` / `home-manager#…` all
    # resolve to the exact pinned revisions (same binary cache as the
    # system). Side effect that replaces a separate keep-flake-inputs
    # module: registry.json holds the inputs' store paths, so they are part
    # of the system closure and survive `nix gc` — no re-downloading every
    # input after each collection.
    registry = pinRegistry;
    nixPath = ["nixpkgs=${inputs.nixpkgs}"];

    gc = {
      automatic = true;
      options = lib.mkDefault "--delete-older-than 7d";
      # A list, as before: launchd takes either form, but the plist that is already installed has
      # the array, and keeping it means a rebuild does not reload the collector for nothing.
      interval = [
        {
          Weekday = 7;
          Hour = 3;
          Minute = 15;
        }
      ];
    };

    optimise.automatic = false;

    # Linux builder VM — builds Linux systems and images from this Mac: the GCP VM image
    # (aarch64-linux; its disk is written inside a VM, so the derivation requires the `kvm` feature),
    # the NixOS laptop config and its installer ISO (x86_64-linux).
    #
    # Apple Virtualization.framework builder (pkgs.darwin.linux-builder-vz) instead of the QEMU one:
    #   - nestedVirtualization boots the guest at EL2, so it has a real /dev/kvm and its own Nix offers
    #     `kvm` (needs an M3 or newer and macOS 15+; this Mac: M5 Max, macOS 27). The QEMU builder has no
    #     /dev/kvm: the guest refuses a `kvm` derivation (every NixOS disk image) even though the
    #     machines line below lists the feature.
    #   - x86_64-linux runs through Rosetta (the vz profile's default; Rosetta is installed here), which
    #     replaces the QEMU binfmt emulation and the `sandbox = false` it needed.
    #   - the guest boots at the first build and powers off after 10 idle minutes (vz.idleTimeout), so
    #     its memory is only taken while it builds.
    # Only host-side settings are changed (cores, memory, disk, nested virtualisation): the guest system
    # stays exactly the one Hydra builds for darwin.linux-builder-vz (a release.nix job), so it comes
    # from the binary cache and one `darwin-rebuild switch` is enough, no step 1 / step 2 bootstrap.
    # Checked 2026-12-24 at this flake's nixpkgs (1e69be93): the guest toplevel .drv is the same with and
    # without the config below; only the darwin-side create-builder changes. Guest settings (binfmt,
    # nix.settings, packages) would change the guest, and then a Linux builder is needed to build the
    # builder: add those only after this one runs.
    linux-builder = {
      enable = true;
      package = pkgs.darwin.linux-builder-vz;
      ephemeral = true; # the builder's store is wiped when the daemon restarts (reboot, rebuild)
      maxJobs = 4;
      systems = ["aarch64-linux" "x86_64-linux"];
      supportedFeatures = ["kvm" "benchmark" "big-parallel" "nixos-test"];
      config.virtualisation = {
        cores = 8; # of 18; the rest stays with the Mac (trading agents, Xcode)
        darwin-builder = {
          memorySize = 16 * 1024; # MiB; taken only while the guest runs
          # MiB; a sparse file, it grows with use and is deleted when the builder restarts. 100 GiB held one
          # architecture's installer image with its closure, not two: the second build ran out of space.
          diskSize = 200 * 1024;
        };
        vz.nestedVirtualization = true;
      };
    };
  };
}
