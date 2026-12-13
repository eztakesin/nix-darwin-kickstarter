{
  lib,
  pkgs,
  my,
  ...
}: let
  # Google's official Android Emulator + SDK, declaratively composed.
  # Full Android-in-a-window (arm64-native, Metal-accelerated, Play
  # Store image); usage: manuals/ or
  #   avdmanager create avd -n pixel -k "system-images;android-36;google_apis_playstore;arm64-v8a"
  #   emulator -avd pixel
  # AVD state lives imperatively in ~/.android (like ~/.julia). Heads
  # up: components are fetched from dl.google.com (~2-3 GiB).
  # Requires config.android_sdk.accept_license = true (flake.nix).
  androidSdk =
    (pkgs.androidenv.composeAndroidPackages {
      includeEmulator = true;
      includeSystemImages = true;
      # 36 是 AGP/Compose 的当前基线; 37 是实机 (Pixel 6a, Android 17) 的 API。
      # 两个都要: compileSdk 停在 36 会把 Compose BOM 压在 2026.06.01
      # (2026.08.00 硬要求 compileSdk 37 — 实测 AAR-metadata 报错),
      # 而 targetSdk 与实机 API 对齐才拿得到新版行为。
      platformVersions = ["36" "37"];
      systemImageTypes = ["google_apis_playstore"];
      abiVersions = ["arm64-v8a"];
    }).androidsdk;

  # Back on plain python314 since 2026-07-25: the macOS 27 libffi
  # trampoline crash was fixed upstream (nixpkgs#541990) and the
  # FixedFfi scaffold in flake.nix was dismantled.
  myPython = pkgs.python314.withPackages (ps:
    with ps; [
      aiohttp
      numpy
      pylint
      pyyaml
      requests
      toml
      python-lsp-server
      pylsp-mypy
      pyls-isort
      # python-lsp-black
      pyls-memestra
      pylsp-rope
      # (2026-09-30) back on the cached build: the flake-level doCheck
      # skip it shared with pipx/pylsp-mypy was retired once 2.3.4
      # passed its suite on Hydra.
      python-lsp-ruff
      ipykernel
      epc
      sexpdata
      pyobjc-core
      six
      inflect
      # pyqt6
      pyqt6-sip
      mnemonic
    ]);
  lspPackages = with pkgs; [
    # Language server for Bash
    bash-language-server
    # C/c++ language server powered by clang
    ccls
    # Language server for Dockerfiles powered by Node.js, TypeScript, and VSCode technologies
    dockerfile-language-server
    # LSP implementation for the fish shell language
    fish-lsp
    kotlin-language-server
    # Language server that offers Lua language support
    lua-language-server
    # Type checker for the Python language
    pyright
    # rust-analyzer comes as a component of the nightly toolchain
    # (home/rust.nix) — toolchain-matched proc-macro server.
    # Opinionated Lua code formatter
    stylua
    # Yet another language server for Nix
    nil
    # Uniform formatter for simple languages, as part of the Tree-sitter ecosystem
    topiary
    # Find and fix problems in your JavaScript code
    eslint
    # HTML/CSS/JSON/ESLint language servers extracted from vscode
    vscode-langservers-extracted
    # Language Server for YAML Files
    yaml-language-server
    # Extensible command line tool or library to format yaml files
    yamlfmt
  ];

  cliPackages = with pkgs; [
    # Fast and extensible multi-platform HTTP/1-2-3 web server with automatic HTTPS
    caddy
    # Ping, but with a graph
    gping
    # Simple tool for making locally-trusted development certificates
    mkcert
    # Command line program to sync files and directories to and from major cloud storage
    rclone
    # Faster Nmap Scanning with Rust
    rustscan
    # Tool for retrieving files using HTTP, HTTPS, and FTP
    wget
    nym

    # Command Line Interface to Rich
    rich-cli
    # Command line interface to the freedesktop.org trashcan
    trash-cli

    # A package manager for Lua modules.
    luarocks
    # Event-driven I/O framework for the V8 JavaScript engine
    nodejs_26
    # Fast, disk space efficient package manager for JavaScript
    pnpm
    # Eclipse Temurin, prebuilt OpenJDK binary
    temurin-bin-26
    # Install and run Python applications in isolated environments
    pipx
    # Extremely fast Python package installer and resolver, written in Rust
    uv

    # Agentic coding tool that lives in your terminal, understands your codebase, and helps you code faster
    claude-code
    # AI agent that brings the power of Gemini directly into your terminal
    # gemini-cli
    # antigravity-cli
    # antigravity-ide
    # AI coding agent built for the terminal
    opencode
    # AI coding agent desktop client
    opencode-desktop
    cursor-cli
    code-cursor
    # Parser generator tool and an incremental parsing library
    tree-sitter
    # Azure CLI (re-enabled once upstream nixpkgs resolved the invoke 3 / fabric
    # evaluation break; paired with OpenTofu/Wrangler in home/devops.nix).
    azure-cli
    google-cloud-sdk

    # Use your ProtonMail account with your local e-mail client
    protonmail-bridge

    # Command line version of the 7-Zip archiver utility
    _7zz
    # Command-line utility for easily compressing and decompressing files and directories
    ouch
    # Archive unpacker program
    unar

    # Convert images into ASCII art on the console
    ascii-image-converter
    # Cut, copy, and paste anything, anywhere, all from the terminal
    clipboard-jh
    # Big set of CLI tools to make/modify/optimize/show/export DJVU files
    djvulibre
    # Program for making large letters out of ordinary text
    figlet
    # Render markdown on the CLI, with pizzazz
    glow
    # Portable command-line driven graphing utility for many platforms
    # gnuplot
    # GNU sed, a batch stream editor
    gnused
    # Software suite to create, edit, compose, or convert bitmap images
    imagemagick
    # jq clone focused on correctness, speed and simplicity
    jaq
    # Small library to render SVG images to Cairo surfaces
    librsvg
    # qalc — unit/currency-aware calculator CLI+REPL (live exchange
    # rates). Usage: manuals/qalc-numbat.md
    # libqalculate
    # Rainbow version of cat
    lolcat
    # Text-mode web browser
    lynx
    # Unit-aware calculator REPL with dimensional analysis (catches
    # `1 m + 1 s` at parse time; ECB rates auto-fetched). Usage:
    # manuals/qalc-numbat.md
    numbat
    # Conversion between documentation formats
    pandoc
    # Optimizer for PNG files
    pngcrush
    # PDF rendering library
    poppler-utils
    # Log file highlighter
    tailspin
    # Text-mode web browser with tables/frames support
    w3m
    ffmpeg-full

    # Portable, fast and modular toolkit for Ethereum application development (forge/cast/anvil/chisel)
    foundry

    # Go programming language
    go
    # Rust: the whole toolchain (nightly, via rust-overlay) and the
    # cargo-* subcommands live in home/rust.nix.

    # Cross-platform Rust rewrite of the GNU coreutils
    uutils-coreutils
    # Rust implementation of GNU diffutils
    uutils-diffutils
    # Rust implementation of GNU findutils
    uutils-findutils
  ];
in {
  # ── ANDROID_HOME (2026-08-29) ──
  #
  # androidenv 的复合 SDK 装在 `<store>/libexec/android-sdk`, 而 Gradle 与
  # Android Studio 都靠 `ANDROID_HOME` (或已弃用的 ANDROID_SDK_ROOT) 找它。
  # 不导出的后果不是"报错说找不到", 而是**工具悄悄回落到 `~/Library/Android/sdk`**
  # —— 那个目录本机确实存在但**只有 platforms/, 没有 build-tools 也没有
  # platform-tools**。于是构建会以一句莫名其妙的缺件报错收场, 而人会去那个
  # 半残的目录里找原因。
  #
  # 两个变量都给: ANDROID_HOME 是现行的, ANDROID_SDK_ROOT 已被 Google 标记弃用
  # 但仍有工具 (含某些 Gradle 插件版本) 只认它。
  #
  # ⚠ 路径**由 nix 表达式求值得到**, 不写死 /nix/store 的哈希 —— 写死的话
  # 每次 SDK 组成变化 (加一个 platformVersion 就会) 都会指向一个已被 GC 的路径。
  home.sessionVariables = {
    ANDROID_HOME = "${androidSdk}/libexec/android-sdk";
    ANDROID_SDK_ROOT = "${androidSdk}/libexec/android-sdk";
  };

  home.packages = with pkgs;
    [
      myPython # Compiler & interpreters
      androidSdk # Android Emulator + SDK (see let-block above)
      # coursera-dl
      nix-prefetch
      deno
      # Julia — julia-bin repacks the official arm64 binaries (no local
      # compile; Pkg works normally, packages live in ~/.julia).
      # Replaces the `julia` brew.
      julia-bin
      # easylpac now ships its own Applications/EasyLPAC.app upstream
      # (nixpkgs#545100, merged 2026-08-10) — the local easylpac-app
      # wrapper was dropped to avoid a colliding bundle at the same path.
      easylpac
      # .app launcher for xournalpp, whose nixpkgs darwin build still
      # ships no bundle (upstream icon; CLI bin comes from the package
      # below). Second-wave PR pending — drop this too once it lands.
      my.pkgs.xournalpp-app
      # Modern media player for macOS
      iina
      # Vector graphics editor
      inkscape-with-extensions
      # Full-featured download manager, rebuilt from scratch with Tauri 2,
      # Vue 3, and Rust — formerly Motrix Next (renamed upstream in v4.0.0;
      # nixpkgs#566586). The bundle is Rayburst.app with a new bundle id,
      # so Dock pin, Spotlight entry and task history did not carry over.
      rayburst
      # General-purpose media player
      mpv
      # Proton Mail official desktop app (repack of the upstream dmg).
      # Updates ride nixpkgs bumps — the app's built-in auto-update is
      # inert in the read-only store copy. protonmail-bridge (separate,
      # for another mailbox via IMAP/SMTP) is unrelated to this app.
      protonmail-desktop
      # Qalculate GUI — same engine as qalc; ships a real .app on darwin
      # (upstream publishes no macOS binaries; brew only has formulae,
      # which are dead on the macOS 27 beta)
      # qalculate-qt
      # Unofficial enhanced version of qBittorrent, a BitTorrent client
      qbittorrent-enhanced
      # TODO: Full-featured e-mail client
      thunderbird
      # Network protocol analyzer — GUI app here (real .app copy in
      # ~/Applications, Spotlight-indexed); bundles tshark/dumpcap CLI.
      # Capture needs sudo (no ChmodBPF on the nix build).
      wireshark
      # Xournal++ is a handwriting Notetaking software with PDF annotation support
      xournalpp
      # zoom.us video conferencing application
      zoom-us
    ]
    ++ lspPackages
    ++ cliPackages;

  # install VS Code via Home Manager
  programs.vscode = {
    enable = true;
    profiles.default.extensions = with pkgs.vscode-extensions;
      [
        rust-lang.rust-analyzer # Advanced Rust language server
        nomicfoundation.hardhat-solidity # Solidity language server by Nomic Foundation (Foundry-aware)
        ms-python.python # Core Python support (debugging, IntelliSense, etc.)
        njpwerner.autodocstring # Auto-generates Python docstrings
        ms-toolsai.jupyter-renderers # Rich output renderers for Jupyter
        graphql.vscode-graphql # GraphQL syntax highlighting and tooling
        prisma.prisma # Prisma schema language support
        cweijan.vscode-database-client2 # GUI client for SQL/NoSQL databases
        esbenp.prettier-vscode # Code formatter using Prettier
        davidanson.vscode-markdownlint # Linter for Markdown files
        gencer.html-slim-scss-css-class-completion # Class name auto-completion for HTML/SCSS
        styled-components.vscode-styled-components # Syntax highlighting for styled-components
        gruntfuggly.todo-tree # Highlights TODOs/FIXMEs in a tree view
        pkief.material-icon-theme # Material Design icons for files/folders
        ms-vscode.hexeditor # Hex editor for binary files
        streetsidesoftware.code-spell-checker # Spell checker for source code and comments
        ms-vscode.anycode # Basic IntelliSense for unsupported languages
        wix.vscode-import-cost # Shows size of imported packages inline
        christian-kohler.path-intellisense # Auto-completes file paths in import statements
        alexdima.copy-relative-path # Adds command to copy relative file path
        ms-vscode.makefile-tools # Makefile support with IntelliSense and debugging
        vscjava.vscode-gradle # Gradle support for Java projects
      ]
      ++ pkgs.vscode-utils.extensionsFromVscodeMarketplace [
        # bbenoist.nix                             # Basic syntax highlighting for Nix
        # jnoortheen.nix-ide                       # Full IDE support for Nix
        # kamadorueda.alejandra                    # Formatter for Nix using Alejandra
        # golang.go                                # Official Go extension with full tooling
        # zxh404.vscode-proto3                     # Protocol Buffers (.proto) support
        # ms-python.vscode-pylance                 # Fast Python language server with type checking
        # ms-python.isort                          # Automatically sorts Python imports
        # ms-python.black-formatter                # Formats Python code using Black
        # ms-toolsai.jupyter                       # Jupyter notebook support
        # ms-toolsai.jupyter-keymap                # Jupyter keyboard shortcuts
        # tamasfe.even-better-toml                 # TOML support with formatting and validation
        # zainchen.json                            # JSON formatting and validation tools
        # ms-vscode.cmake-tools                    # CMake support for C++ projects
        # timonwong.shellcheck                     # Shell script linting with ShellCheck
        # foxundermoon.shell-format                # Formatter for shell scripts
        # editorconfig.editorconfig                # Enforces .editorconfig settings
        # dbaeumer.vscode-eslint                   # JavaScript/TypeScript linting with ESLint
        # donjayamanne.githistory                  # View Git file history and logs
        # mhutchie.git-graph                       # Visual Git graph viewer
        # codezombiech.gitignore                   # .gitignore support with templates
        # oderwat.indent-rainbow                   # Colorizes indentation levels
        # shardulm94.trailing-spaces               # Highlights trailing whitespace
        # mechatroner.rainbow-csv                  # Colorizes CSV/TSV files
        # yzhang.markdown-all-in-one               # All-in-one Markdown support
        # bierner.markdown-checkbox                # Checkbox support in Markdown
        # bierner.markdown-mermaid                 # Mermaid diagram support in Markdown
        # bradlc.vscode-tailwindcss                # IntelliSense and linting for Tailwind CSS
        # catppuccin.catppuccin-vsc                # Catppuccin color theme
        # bierner.emojisense                       # Emoji auto-completion
        # irongeek.vscode-env                      # Syntax highlighting and support for .env files
        # eg2.vscode-npm-script                    # Run/manage npm scripts from VSCode
        # firefox-devtools.vscode-firefox-debug    # Debug web apps using Firefox
        # bodil.file-browser                       # File browser sidebar
        # rioj7.commandonallfiles                  # Run commands on all files in workspace
        {
          name = "nix";
          publisher = "bbenoist";
          version = "1.0.1";
          sha256 = "sha256-qwxqOGublQeVP2qrLF94ndX/Be9oZOn+ZMCFX1yyoH0=";
        }
        {
          name = "emojisense";
          publisher = "bierner";
          version = "0.10.0";
          sha256 = "sha256-PD8edYuJu6QHPYIM08kV85LuKh0H0/MIgFmMxSJFK5M=";
        }
        {
          name = "markdown-checkbox";
          publisher = "bierner";
          version = "0.4.0";
          sha256 = "sha256-AoPcdN/67WOzarnF+GIx/nans38Jan8Z5D0StBWIbkk=";
        }
        {
          name = "markdown-mermaid";
          publisher = "bierner";
          version = "1.32.0";
          sha256 = "sha256-1LlRTkskBAlYV+fq3GVyOUGYXbILvKIByBu2uKwTUUc=";
        }
        {
          name = "file-browser";
          publisher = "bodil";
          version = "0.2.11";
          sha256 = "sha256-yPVhhsAUZxnlhj58fXkk+yhxop2q7YJ6X4W9dXGKJfo=";
        }
        {
          name = "vscode-tailwindcss";
          publisher = "bradlc";
          version = "0.15.0";
          sha256 = "sha256-W31OlLnRK4YECKToeG6gfpnvjbVHt4BToSF01lGwvEM=";
        }
        {
          name = "catppuccin-vsc";
          publisher = "catppuccin";
          version = "3.19.0";
          sha256 = "sha256-6/NHZkg37b6RyZIP89FMltSii+7sC5UTfHYFgyYyl4A=";
        }
        {
          name = "gitignore";
          publisher = "codezombiech";
          version = "0.10.0";
          sha256 = "sha256-WTKVHrhBeAocP+stskFsSFtd0aR3u1TTEMYtdxj1tlY=";
        }
        {
          name = "vscode-eslint";
          publisher = "dbaeumer";
          version = "3.0.24";
          sha256 = "sha256-ZQVzpSSLf3tpO4QtLjbCOje3L5/EqzT9A9IOssl6e54=";
        }
        {
          name = "binary-plist";
          publisher = "dnicolson";
          version = "2.0.0";
          sha256 = "sha256-d4x6oD5FXPzMhW5wSc+NHDxhq+sIf93l5Vgn/rUDT14=";
        }
        {
          name = "githistory";
          publisher = "donjayamanne";
          version = "0.6.20";
          sha256 = "sha256-nEdYS9/cMS4dcbFje23a47QBZr9eDK3dvtkFWqA+OHU=";
        }
        {
          name = "protobuf-vsc";
          publisher = "drblury";
          version = "1.6.6";
          sha256 = "sha256-uMyxdLptaLZBlLEugvYQgJTZCtysmnZix9faXsQfHGk=";
        }
        {
          name = "editorconfig";
          publisher = "editorconfig";
          version = "0.18.2";
          sha256 = "sha256-y8A3D/IEvBbYSj7mgwU2/AQ1WFb6DolasGThoDz8uEo=";
        }
        {
          name = "vscode-firefox-debug";
          publisher = "firefox-devtools";
          version = "2.15.0";
          sha256 = "sha256-hBj0V42k32dj2gvsNStUBNZEG7iRYxeDMbuA15AYQqk=";
        }
        {
          name = "shell-format";
          publisher = "foxundermoon";
          version = "7.2.8";
          sha256 = "sha256-Z3vmRzqPCxkQbn39I54bh/ND+0HcE9iFUhKQ29GRd7o=";
        }
        {
          name = "go";
          publisher = "golang";
          version = "0.53.1";
          sha256 = "sha256-sgZFI3iWioecvh05bTvT/gJU0zEf79P1xs6vzGkBTWU=";
        }
        {
          name = "vscode-graphql-syntax";
          publisher = "graphql";
          version = "1.3.10";
          sha256 = "sha256-EY6BHl5ICcs3FuuenoadDXLLPSe8+2VAAydqo/YrtaE=";
        }
        {
          name = "vscode-env";
          publisher = "irongeek";
          version = "0.1.0";
          sha256 = "sha256-URq90lOFtPCNfSIl2NUwihwRQyqgDysGmBc3NG7o7vk=";
        }
        {
          name = "nix-ide";
          publisher = "jnoortheen";
          version = "0.5.9";
          sha256 = "sha256-hPOcp6Yksgfu1+In21/gJ3MthV8JUV5WaRpYHvo5GGk=";
        }
        {
          name = "alejandra";
          publisher = "kamadorueda";
          version = "1.0.0";
          sha256 = "sha256-COlEjKhm8tK5XfOjrpVUDQ7x3JaOLiYoZ4MdwTL8ktk=";
        }
        {
          name = "rainbow-csv";
          publisher = "mechatroner";
          version = "3.24.1";
          sha256 = "sha256-xZpK6pJNXnxudauzJihEi9VASRXi89+hn7vfF33qRgY=";
        }
        {
          name = "git-graph";
          publisher = "mhutchie";
          version = "1.30.0";
          sha256 = "sha256-sHeaMMr5hmQ0kAFZxxMiRk6f0mfjkg2XMnA4Gf+DHwA=";
        }
        {
          name = "black-formatter";
          publisher = "ms-python";
          version = "2026.5.11321003";
          sha256 = "sha256-4p/uKwSHg5HP4qp18eb35Lkb+SDhk4k+oIlEjIqBLOs=";
        }
        {
          name = "debugpy";
          publisher = "ms-python";
          version = "2026.7.11331010";
          sha256 = "sha256-WG6uB+q3qnIw5+RWN/774dL04YSdGCE3bN8fzhjl4ck=";
        }
        {
          name = "isort";
          publisher = "ms-python";
          version = "2026.5.11331015";
          sha256 = "sha256-zXFUMizE6ClEgzpKD/4mYUgOkoYCFHlkzLfcWDAJ/oY=";
        }
        {
          name = "vscode-pylance";
          publisher = "ms-python";
          version = "2026.2.103";
          sha256 = "sha256-6KnX4sLhCVQEoDt7EWmYUeDHiFgp+Jxz51bf29Ho57M=";
        }
        {
          name = "vscode-python-envs";
          publisher = "ms-python";
          version = "1.33.2026051501";
          sha256 = "sha256-V5anlwzLt0V08HsO6TCBIUPD3VPhyohg7YnSc/1++GE=";
        }
        {
          name = "jupyter";
          publisher = "ms-toolsai";
          version = "2025.10.2026051401";
          sha256 = "sha256-bVdHaezdeu+SqjbfHK/6LddRuMkWK9FmSUZz6K8ktXE=";
        }
        {
          name = "jupyter-keymap";
          publisher = "ms-toolsai";
          version = "1.1.2";
          sha256 = "sha256-9BLyBZzZ0Z6QQ05QSxFJYNZmZDc5O3eYkCxe/UsmKws=";
        }
        {
          name = "vscode-jupyter-cell-tags";
          publisher = "ms-toolsai";
          version = "0.1.9";
          sha256 = "sha256-XODbFbOr2kBTzFc0JtjiDUcCDBX1Hd4uajlil7mhqPY=";
        }
        {
          name = "vscode-jupyter-slideshow";
          publisher = "ms-toolsai";
          version = "0.1.6";
          sha256 = "sha256-fnsMrrcYdz6BzUWMd9pAOQGTjmtEbQeoVYG20VWxCsM=";
        }
        {
          name = "cmake-tools";
          publisher = "ms-vscode";
          version = "1.24.15";
          sha256 = "sha256-y0X5D7fgFbMfJg3O3GOxuayCuvI/0otU0QBeeYOrGLk=";
        }
        {
          name = "cpp-devtools";
          publisher = "ms-vscode";
          version = "0.6.1";
          sha256 = "sha256-8Mr5Dob8gBlvr5yBK6RTK/EBeMKBIPc8K2p/HH0O4C0=";
        }
        {
          name = "indent-rainbow";
          publisher = "oderwat";
          version = "8.3.1";
          sha256 = "sha256-dOicya0B2sriTcDSdCyhtp0Mcx5b6TUaFKVb0YU3jUc=";
        }
        {
          name = "commandonallfiles";
          publisher = "rioj7";
          version = "0.6.0";
          sha256 = "sha256-fPN1bQY96a0bnuq3OeUQTeI67uvPFYPnE6+fKYngUcU=";
        }
        {
          name = "trailing-spaces";
          publisher = "shardulm94";
          version = "0.4.1";
          sha256 = "sha256-pLE1bfLRxjlm/kgU9nmtiPBOnP05giQnWq6bexrrIZY=";
        }
        {
          name = "even-better-toml";
          publisher = "tamasfe";
          version = "0.21.2";
          sha256 = "sha256-IbjWavQoXu4x4hpEkvkhqzbf/NhZpn8RFdKTAnRlCAg=";
        }
        {
          name = "shellcheck";
          publisher = "timonwong";
          version = "0.39.5";
          sha256 = "sha256-8f9LGmNE8ilPYZmbJpmmAx9DkKJXbQzAia11rM3wTec=";
        }
        {
          name = "markdown-all-in-one";
          publisher = "yzhang";
          version = "3.6.3";
          sha256 = "sha256-xJhbFQSX1DDDp8iE/R8ep+1t5IRusBkvjHcNmvjrboM=";
        }
        {
          name = "json";
          publisher = "zainchen";
          version = "2.0.2";
          sha256 = "sha256-nC3Q8KuCtn/jg1j/NaAxWGvnKe/ykrPm2PUjfsJz8aI=";
        }
        {
          name = "swift-vscode";
          publisher = "swiftlang";
          version = "2.18.1";
          sha256 = "sha256-SayqcLZvKREZ8K8vj3HnxkrrDLCfcbJIfV01idvN8F0=";
        }
        {
          name = "vscode-stripe";
          publisher = "stripe";
          version = "4.2.1";
          sha256 = "sha256-2Bxc6DqyBSKjw5Yy3/U3yOQ2IiXMrEQfJk/zxbVF2ng=";
        }
      ];
  };
}
