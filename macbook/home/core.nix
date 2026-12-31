{
  lib,
  pkgs,
  my,
  ...
}: let
  isDistributable = (my.features or {}).distributable or true;

  # Google's official Android Emulator + SDK, declaratively composed (proprietary license;
  # omitted whenever `my.features.distributable` is true).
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
    # Removed standalone `eslint` CLI from host toolchain (Layer 1 hardening):
    # ESLint executes arbitrary JS inside workspace config files (.eslintrc.cjs /
    # eslint.config.js). Run inside a disposable VM or project `nix develop` instead.
    # eslint
    # HTML/CSS/JSON/ESLint language servers extracted from vscode
    vscode-langservers-extracted
    # Language Server for YAML Files
    yaml-language-server
    # Extensible command line tool or library to format yaml files
    yamlfmt
  ];

  cliPackages = with pkgs;
    [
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
      # Event-driven I/O framework for the V8 JavaScript engine.
      # Retained on host ONLY because Antigravity/Claude MCP servers and LSPs rely
      # on `node` (do NOT enable conflicting host `node-tripwire` wrappers while
      # these MCP plugins remain active). Install lifecycle hooks are disabled via
      # `NPM_CONFIG_IGNORE_SCRIPTS=true` (shell + launchd user env) and `~/.npmrc`.
      # NOTE: `ignore-scripts` does NOT block `npx`, `npm run`, or direct `node`
      # execution — run untrusted JS/Web3 repos strictly inside a disposable VM.
      nodejs_26
      # Removed standalone `pnpm` from host toolchain (Layer 1 hardening):
      # no workspace project uses pnpm-lock.yaml; use a disposable VM or `nix develop`.
      # pnpm
      # Eclipse Temurin, prebuilt OpenJDK binary
      temurin-bin-26
      # Install and run Python applications in isolated environments
      pipx
      # Extremely fast Python package installer and resolver, written in Rust
      uv
    ]
    ++ lib.optionals (!isDistributable) [
      # Agentic coding CLI tools (proprietary; enabled only when distributable = false)
      claude-code
      cursor-cli
      # Cursor IDE itself is managed below via `programs.cursor` so its
      # security settings stay declaratively enforced alongside VS Code.
    ]
    ++ [
      # Parser generator tool and an incremental parsing library
      tree-sitter
      # Azure CLI (re-enabled once upstream nixpkgs resolved the invoke 3 / fabric
      # evaluation break; paired with OpenTofu/Wrangler in home/devops.nix).
      azure-cli
      google-cloud-sdk
      opencode
      # `opencode-desktop` moved to `environment.systemPackages` (modules/darwin/app-integrity.nix)
      # so `/Applications/Nix Apps/OpenCode.app` is root-owned and read-only (Layer 2).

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
  # Common security baseline enforced on every activation for BOTH VS Code and Cursor.
  # Every key here was verified present in both Visual Studio Code.app and Cursor.app
  # (`Contents/Resources/app`). Paired with `mutableUserSettings = true` so interactive
  # UI tweaks (theme, font size, etc.) stay writable while security keys are re-asserted.
  #
  # Defense-in-depth lesson from the 2026-12-10 Blockvora incident:
  #   - Trigger 1 hijacked VS Code's integrated terminal via `.vscode/settings.json`
  #     (did NOT use tasks.json -> disabling auto-tasks alone would NOT block it).
  #   - Trigger 2 used `.vscode/tasks.json` (`runOn: "folderOpen"`).
  #   - Primary boundary remains Workspace Trust (NEVER trust untrusted repos) +
  #     opening interview/untrusted code only inside a disposable VM/container.
  commonIdeSecuritySettings = {
    "security.workspace.trust.enabled" = true;
    "security.workspace.trust.startupPrompt" = "always";
    "security.workspace.trust.untrustedFiles" = "prompt";
    "security.workspace.trust.banner" = "always";
    "security.workspace.trust.emptyWindow" = false;

    "task.allowAutomaticTasks" = "off";
    "npm.autoDetect" = "off";
    "npm.fetchOnlinePackageInfo" = false;
    "telemetry.telemetryLevel" = "off";
  };

  # Extra security keys verified in Visual Studio Code.app (plus installed
  # ms-vscode.makefile-tools and ms-vscode.cmake-tools extensions).
  # Omitted from Cursor because grep against Cursor.app returned 0 matches for:
  #   terminal.integrated.allowInUntrustedWorkspace, makefile.configureOnOpen,
  #   cmake.configureOnOpen, chat.tools.global.autoApprove,
  #   chat.tools.terminal.enableAutoApprove,
  #   chat.tools.terminal.autoApproveWorkspaceNpmScripts,
  #   chat.tools.terminal.blockDetectedFileWrites
  vscodeSecuritySettings =
    commonIdeSecuritySettings
    // {
      "terminal.integrated.allowInUntrustedWorkspace" = false;
      "makefile.configureOnOpen" = false;
      "cmake.configureOnOpen" = false;

      # Block AI chat tools from silently auto-approving shell commands or
      # workspace npm scripts (overrides any stale chat.tools.terminal.autoApprove entries).
      "chat.tools.global.autoApprove" = false;
      "chat.tools.terminal.enableAutoApprove" = false;
      "chat.tools.terminal.autoApproveWorkspaceNpmScripts" = false;
      "chat.tools.terminal.blockDetectedFileWrites" = "outsideWorkspace";

      # Declaratively enable Agent Skills discovery for VS Code GitHub Copilot
      # (Student Pack reads ~/.claude/skills/* managed by home/agent-skills.nix).
      "chat.useAgentSkills" = true;
    };

  cursorSecuritySettings = commonIdeSecuritySettings;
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
  home.sessionVariables =
    (lib.optionalAttrs (!isDistributable) {
      ANDROID_HOME = "${androidSdk}/libexec/android-sdk";
      ANDROID_SDK_ROOT = "${androidSdk}/libexec/android-sdk";
    })
    // {
      # Layer 1 JS/npm hardening: disable npm/pnpm install lifecycle scripts and enforce a 7-day
      # package quarantine via environment variables (take precedence over project `.npmrc`).
      # Also exported to macOS GUI apps via `launchd.user.agents.npm-hardening-env`
      # in `modules/darwin/perimeter.nix`. Note: does NOT restrict `npx`, `npm run`, or direct
      # `node` execution. Override only for trusted packages with `--ignore-scripts=false`.
      NPM_CONFIG_IGNORE_SCRIPTS = "true";
      NPM_CONFIG_MIN_RELEASE_AGE = "7";
      NPM_CONFIG_AUDIT = "true";
      PNPM_CONFIG_IGNORE_SCRIPTS = "true";
    };

  # Secondary fallback `~/.npmrc` backed by read-only `/nix/store`. Note that a
  # project-local `.npmrc` overrides `~/.npmrc`, so the ENV vars above (and the
  # launchd agent for GUI apps) are the authoritative enforcement layer.
  home.file.".npmrc".text = ''
    ignore-scripts=true
    min-release-age=7
    audit=true
    fund=false
  '';

  home.packages = with pkgs;
    [
      myPython # Compiler & interpreters
      # coursera-dl
      nix-prefetch
      # Removed standalone `deno` from host toolchain (Layer 1 hardening):
      # no workspace project uses deno.json; run in a disposable VM or `nix develop`.
      # deno
      # Julia — julia-bin repacks the official arm64 binaries (no local
      # compile; Pkg works normally, packages live in ~/.julia).
      # Replaces the `julia` brew.
      julia-bin
      # All Nix GUI .app bundles (easylpac, xournalpp-app, iina, inkscape,
      # rayburst, mpv, protonmail-desktop, qbittorrent-enhanced, thunderbird,
      # wireshark, xournalpp, zoom-us) moved to `environment.systemPackages`
      # in `modules/darwin/app-integrity.nix` so they deploy root-owned and read-only under
      # `/Applications/Nix Apps/` (Layer 2 hardening).
    ]
    ++ lib.optionals (!isDistributable) [androidSdk]
    ++ lspPackages
    ++ cliPackages;

  # Manage VS Code settings and extensions declaratively via Home Manager.
  # Layer 2 hardening:
  # - `package = null`: Visual Studio Code.app is installed via
  #   `environment.systemPackages` (modules/darwin/app-integrity.nix) into root-owned, read-only
  #   `/Applications/Nix Apps/Visual Studio Code.app` so same-user malware cannot
  #   inject into `@vscode/deviceid/dist/index.js` (CCCS TA25-0064).
  # - `mutableExtensionsDir = false`: `~/.vscode/extensions` becomes a read-only
  #   `/nix/store` symlink, blocking extension sideloading and imperative updates.
  #   (On first switch on an existing Mac, remove any old mutable `~/.vscode/extensions`
  #   directory first so Home Manager can replace it with the read-only symlink.)
  programs.vscode = {
    enable = true;
    package = null;
    mutableExtensionsDir = false;
    profiles.default = {
      mutableUserSettings = true;
      enableUpdateCheck = false;
      enableExtensionUpdateCheck = false;
      userSettings = vscodeSecuritySettings;
      extensions = with pkgs.vscode-extensions;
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
          # Removed `wix.vscode-import-cost` (Layer 1 surface reduction): evaluates
          # imported JS packages inside the IDE extension host. Note that other
          # installed extensions (rust-analyzer, Gradle, Hardhat, Prettier) also
          # execute workspace code once a folder is trusted — Workspace Trust and
          # disposable VM isolation remain the primary security gate.
          christian-kohler.path-intellisense # Auto-completes file paths in import statements
          alexdima.copy-relative-path # Adds command to copy relative file path
          ms-vscode.makefile-tools # Makefile support with IntelliSense and debugging
          vscjava.vscode-gradle # Gradle support for Java projects
          # Runtime extension dependencies explicitly declared so locking
          # `mutableExtensionsDir = false` does not break stripe / swift-vscode.
          ms-dotnettools.vscode-dotnet-runtime # Required by stripe.vscode-stripe
          llvm-vs-code-extensions.lldb-dap # Required by swiftlang.swift-vscode
        ]
        ++ lib.optionals (!isDistributable) (pkgs.vscode-utils.extensionsFromVscodeMarketplace [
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
          # Removed `bradlc.vscode-tailwindcss` (Layer 1 surface reduction):
          # Evaluates workspace `tailwind.config.js` in trusted workspaces (CCCS
          # TA25-0064 documented a whitespace-padded `tailwind.config.js` loader
          # triggered when interacting with a repo, without naming this extension
          # specifically). Note that rust-analyzer, Gradle, Hardhat, and Prettier
          # also run workspace code once trusted; Workspace Trust + VM isolation
          # remain the primary boundary.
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
          # Removed `dbaeumer.vscode-eslint` (Layer 1 surface reduction):
          # Loads and executes workspace `.eslintrc*` / `eslint.config.*` and local
          # `node_modules/eslint` in trusted workspaces.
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
        ]);
    };
  };

  # Manage Cursor settings declaratively via Home Manager (only when distributable = false).
  # Layer 2 hardening: `package = null` because `code-cursor` is installed via
  # `environment.systemPackages` (modules/darwin/app-integrity.nix) into root-owned, read-only
  # `/Applications/Nix Apps/Cursor.app`, preventing `@vscode/deviceid/dist/index.js`
  # injection while keeping Cursor's built-in extension dir functional.
  programs.cursor = {
    enable = !isDistributable;
    package = null;
    profiles.default = {
      mutableUserSettings = true;
      userSettings = cursorSecuritySettings;
    };
  };
}
