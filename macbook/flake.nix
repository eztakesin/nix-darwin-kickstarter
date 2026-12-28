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
      inputs.rust-overlay.overlays.default
      # qBittorrent 5.2.4 uses deprecated Q_OS_MAC flagged by Qt 6.12 `-pedantic-errors`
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
      # joshuto 0.9.9 requires libgit2 < 1.8.0 while nixpkgs ships 1.9.x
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
      builtins.all (l: l.redistributable or true) licenses;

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
            android_sdk.accept_license = true;
          };
      };

    mkDarwin = {myBase}: let
      distributable = (myBase.features or {}).distributable or true;
      pkgsSet = mkPkgs distributable;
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
