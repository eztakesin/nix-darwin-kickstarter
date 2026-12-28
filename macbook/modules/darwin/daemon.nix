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
  cacheUrls = [
    ("https://nix-community." + "cachix.org")
    "https://cache.nixos.org/"
  ];
  cacheKeys = [
    ("nix-community.cachix.org-1:" + "mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs=")
    ("cache.nixos.org-1:" + "6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY=")
  ];
in {
  nix = {
    enable = true;
    package = pkgs.nixVersions.latest;
    channel.enable = false;

    settings = {
      experimental-features = "nix-command flakes";
      "auto-optimise-store" = false;
      "builders-use-substitutes" = true;
      require-sigs = true;
      allowed-users = ["*"];
      trusted-users = lib.mkForce ["root"];
      substituters = cacheUrls;
      "trusted-public-keys" = cacheKeys;
      flake-registry = "";
      connect-timeout = 10;
      download-attempts = 3;
      stalled-download-timeout = 10;
      nix-path = "nixpkgs=${inputs.nixpkgs}";
    };

    registry = pinRegistry;
    nixPath = ["nixpkgs=${inputs.nixpkgs}"];

    gc = {
      automatic = true;
      options = lib.mkDefault ("--delete-older" + "-than 7d");
      interval = {
        Weekday = 7;
        Hour = 3;
        Minute = 15;
      };
    };

    optimise.automatic = false;

    linux-builder = {
      enable = true;
      package = pkgs.darwin.linux-builder-vz;
      ephemeral = true;
      maxJobs = 4;
      systems = ["aarch64-linux" "x86_64-linux"];
      supportedFeatures = ["kvm" "benchmark" "big-parallel" "nixos-test"];
      config.virtualisation = {
        cores = 8;
        darwin-builder = {
          memorySize = 16 * 1024;
          diskSize = 100 * 1024;
        };
        vz.nestedVirtualization = true;
      };
    };
  };
}
