{
  description = "Cobalt for Apple Silicon macOS (nix-darwin + home-manager)";

  nixConfig = {
    substituters = ["https://cache.nixos.org"];
  };

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

    nix-darwin = {
      url = "github:nix-darwin/nix-darwin";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    home-manager = {
      type = "github";
      owner = "nix-community";
      repo = "home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    # Official Rust dist binaries repackaged as coherent toolchains
    # (nightly channel, per-component extensions). See home/rust.nix.
    rust-overlay = {
      url = "github:oxalica/rust-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    darwin-emacs = {
      url = "github:nix-giant/nix-darwin-emacs";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    darwin-emacs-packages = {
      url = "github:nix-community/emacs-overlay";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    twist.url = "github:emacs-twist/twist.nix";

    emacs-config = {
      url = "github:klchen0112/emacs-config-package";
      inputs.twist.follows = "twist";
    };
  };

  outputs = {
    self,
    nixpkgs,
    nix-darwin,
    home-manager,
    darwin-emacs,
    darwin-emacs-packages,
    ...
  } @ inputs: let
    targetArch = "aarch64-darwin";
    lib = nixpkgs.lib;

    overlays = [
      darwin-emacs.overlays.emacs
      darwin-emacs-packages.overlays.package
      (import ./overlays/emacs.nix)
      # Provides pkgs.rust-bin.* — consumed by home/rust.nix.
      inputs.rust-overlay.overlays.default
      # qbittorrent-enhanced on darwin: Qt 6.12 (nixpkgs 67c8881f, 2026-10-08)
      # marks Q_OS_MAC deprecated, and qBittorrent's -pedantic-errors build
      # turns the two remaining `#ifdef Q_OS_MAC` (log/loglistview.cpp,
      # optionsdialog.cpp; macOS-only code) into hard errors, so Hydra has no
      # darwin build. Mirrors upstream qBittorrent 6164ed1178 ("Replace
      # deprecated Q_OS_MAC macro"), which is on master only — not in 5.2.4
      # nor in Enhanced 5.2.4.10. DROP once the pin's clean
      # qbittorrent-enhanced is cached again.
      (final: prev: {
        qbittorrent-enhanced = prev.qbittorrent-enhanced.overrideAttrs (old: {
          postPatch =
            (old.postPatch or "")
            + ''
              sed -i -E 's/\bQ_OS_MAC\b/Q_OS_MACOS/' \
                src/gui/log/loglistview.cpp src/gui/optionsdialog.cpp
            '';
        });
      })
      # joshuto 0.9.9: cargoSetupHook now globally exports LIBGIT2_NO_VENDOR=1
      # and LIBZ_SYS_STATIC=0, but joshuto locks libgit2-sys 0.16.2+1.7.2
      # (requiring libgit2 >= 1.7.2, < 1.8.0) while nixpkgs ships libgit2 1.9.7,
      # and nixpkgs' joshuto package wasn't updated (same pattern as nixpkgs'
      # amp/yek/klipper-estimator). Override LIBGIT2_NO_VENDOR=0 in preBuild to
      # build the vendored libgit2 1.7.2 copy, and provide pkg-config + zlib for
      # libz-sys. DROP once nixpkgs fixes joshuto and Hydra caches it again.
      (final: prev: {
        joshuto = prev.joshuto.overrideAttrs (old: {
          nativeBuildInputs = (old.nativeBuildInputs or []) ++ [final.pkg-config];
          buildInputs = (old.buildInputs or []) ++ [final.zlib];
          preBuild =
            (old.preBuild or "")
            + ''
              export LIBGIT2_NO_VENDOR=0
            '';
        });
      })
    ];

    redistributableOnly = pkg: let
      rawLicense = pkg.meta.license or [];
      licenses =
        if builtins.isList rawLicense
        then rawLicense
        else [rawLicense];
    in
      builtins.all (l: (l.free or true) || (l.redistributable or false)) licenses;

    mkPkgs = distributable:
      import nixpkgs {
        system = targetArch;
        inherit overlays;
        config =
          if distributable
          then {
            allowUnfree = false;
            allowUnfreePredicate = redistributableOnly;
            android_sdk.accept_license = false;
          }
          else {
            allowUnfree = true;
            # Required by androidenv (Android SDK/emulator in home/core.nix).
            android_sdk.accept_license = true;
          };
      };

    mkDarwin = {myBase}: let
      distributable = (myBase.features or {}).distributable or true;
      pkgsSet = mkPkgs distributable;
      # NOTE: must use the OVERLAID pkgs, not nixpkgs.legacyPackages —
      # custom packages that wrap or depend on overlay-fixed packages
      # would otherwise resolve to the broken/uncached plain-unstable variants.
      customPkgs = import ./pkgs {
        inherit lib inputs;
        pkgs = pkgsSet;
      };
      myData = myBase // {pkgs = customPkgs;};
      host = myData.hostName;
      account = myData.user.username;
      mail = myData.user.email;
      moduleArgs =
        inputs
        // {
          inherit inputs;
          system = targetArch;
          pkgs = pkgsSet;
          hostname = host;
          username = account;
          useremail = mail;
          my = myData;
        };
    in
      nix-darwin.lib.darwinSystem {
        system = targetArch;
        specialArgs = moduleArgs;
        modules = [
          # Generation label: `darwin-rebuild --list-generations` shows
          # "<date>.<commit>" instead of bare numbers, so rollback targets are
          # identifiable. Falls back to "dirty" silently — this tree is often
          # dirty mid-iteration, and a lib.warn here would spam every eval.
          {
            system.configurationRevision = self.rev or null;
            system.darwinLabel =
              if self ? shortRev
              then "${lib.substring 0 8 self.sourceInfo.lastModifiedDate}.${self.shortRev}"
              else "dirty";
          }
          ./modules/darwin/daemon.nix
          ./modules/darwin/perimeter.nix
          ./modules/darwin/app-integrity.nix
          ./modules/darwin/workstation.nix
          (home-manager.darwinModules.home-manager)
          {
            home-manager = {
              useGlobalPkgs = true;
              useUserPackages = true;
              backupFileExtension = "backup";
              extraSpecialArgs = moduleArgs;
              users.${account} = {
                imports = [./home];
              };
            };
          }
        ];
      };

    localMy = import ./my;
    publicMy = import ./my/public.nix;
  in {
    darwinConfigurations =
      {
        # Public redistributable target using only public.nix defaults (`operator`).
        cobalt-darwin-dist = mkDarwin {myBase = publicMy;};
        # Default Apple Silicon target merging my/public.nix + optional git-ignored my/private.nix.
        cobalt-darwin = mkDarwin {myBase = localMy;};
      }
      // lib.optionalAttrs (localMy.hostName != "cobalt-darwin") {
        "${localMy.hostName}" = mkDarwin {myBase = localMy;};
      };

    formatter.${targetArch} = nixpkgs.legacyPackages.${targetArch}.alejandra;

    devShells.${targetArch}.default = (mkPkgs true).mkShellNoCC {
      packages = [(mkPkgs true).nvfetcher];
    };
  };
}
