{
  config,
  pkgs,
  ...
}: let
  # Nightly toolchain from rust-overlay (oxalica's; it repackages the
  # official rust dist binaries, so nothing is compiled locally and no
  # Hydra cache is involved). Pinned by flake.lock — bump with
  # `nix flake update rust-overlay`.
  #
  # selectLatestNightlyWith (rather than a hardcoded date) picks the
  # newest nightly in the locked overlay that actually ships every
  # component requested below; individual nightlies do occasionally miss
  # one, which would otherwise break eval.
  #
  # `default` already bundles rustc/cargo/clippy/rustfmt; the extensions
  # add:
  #   rust-src      — rust-analyzer needs it to navigate into std
  #   llvm-tools    — required by cargo-llvm-cov
  #   rust-analyzer — toolchain-matched LSP: its proc-macro server ABI
  #                   tracks this exact nightly (the nixpkgs build was
  #                   dropped from core.nix in favour of this)
  rustToolchain = pkgs.rust-bin.selectLatestNightlyWith (
    toolchain:
      toolchain.default.override {
        extensions = ["rust-src" "llvm-tools" "rust-analyzer"];
        # wasm32: EVM/blockchain tooling and wasm experiments.
        #
        # x86_64-linux-musl / aarch64-linux-musl: cross-compile static Rust
        # collectors (`feed` / `feed-hub`) for both x86_64 (VPS / Azure B2ats_v2)
        # and ARM64 (Azure B2pts_v2 / OCI Ampere) Linux hosts. musl avoids glibc
        # coupling and keeps target VMs free of a ~1.5GB Rust toolchain.
        # Each target's std must be present *here*; cargo-zigbuild below only
        # supplies the linker, so omitting a target fails with "can't find crate
        # for `std`".
        targets = [
          "wasm32-unknown-unknown"
          "x86_64-unknown-linux-musl"
          "aarch64-unknown-linux-musl"
        ];
      }
  );
in {
  home.packages =
    [rustToolchain]
    ++ (with pkgs; [
      # ── cargo subcommands ──
      # Manage dependencies from the command line (cargo add/rm/upgrade)
      cargo-edit
      # Display outdated dependencies
      cargo-outdated
      # Audit Cargo.lock against the RustSec advisory database
      cargo-audit
      # Lint for unused dependencies
      cargo-machete
      # Expand macros to see what they generate
      cargo-expand
      # Coverage reports (needs the llvm-tools extension above)
      cargo-llvm-cov

      # ── cross-compilation: aarch64-darwin → x86_64-linux ──
      # zig ships a C compiler with bundled libc headers for every target it
      # knows, so it can act as the cross-linker that a darwin host otherwise
      # lacks — no cross-gcc, no Linux builder VM. cargo-zigbuild is the thin
      # cargo wrapper that points rustc's linker at it.
      #
      # Only viable because everything being cross-built links pure-Rust TLS
      # (rustls); a crate that pulled in OpenSSL would still need a
      # cross-compiled C library and this pair would not be enough.
      #
      #   cargo zigbuild --release -p feed \
      #     --target x86_64-unknown-linux-musl
      cargo-zigbuild
      zig
    ]);

  # Cargo's global config. Kept as a plain home.file rather than
  # oxalica's generated-CARGO_HOME-with-symlinks construction: that
  # buys an immutable config at the cost of a fragile store path that
  # has to re-link every mutable cargo dir. CARGO_HOME stays at the
  # default ~/.cargo, so only this one file is nix-managed.
  home.file.".cargo/config.toml".text = ''
    [build]
    # Keep target/ out of project directories — on macOS this also keeps
    # multi-GB build artifacts away from Spotlight indexing and backups.
    # Caveat: tooling that hardcodes ./target needs an explicit path.
    target-dir = "${config.xdg.cacheHome}/cargo/target"

    [resolver]
    # Prefer dependency versions compatible with the project's MSRV.
    incompatible-rust-versions = "fallback"

    [registry]
    # macOS counterpart of oxalica's cargo:libsecret — crates.io tokens
    # live in the login Keychain instead of a plaintext credentials file.
    global-credential-providers = ["cargo:token", "cargo:macos-keychain"]
  '';
}
