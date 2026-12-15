{
  lib,
  my,
  ...
}: let
  # Single immutable source of truth built by pkgs/agent-skills.nix from
  # nvfetcher-pinned upstream repos (update manually via `just update-skills`).
  skillRoot = "${my.pkgs.agent-skills}/share/agent-skills";

  skillNames = [
    "app-store-review"
    "compose-expert"
    "core-data-expert"
    "mobile-security-skill"
    "spm-build-analysis"
    "swift-concurrency"
    "swift-testing-expert"
    "swiftui-expert-skill"
    "xcode-build-benchmark"
    "xcode-build-fixer"
    "xcode-build-orchestrator"
    "xcode-compilation-analyzer"
    "xcode-project-analyzer"
  ];

  # Link each skill individually so parent directories remain writable for
  # runtime state (e.g. ~/.claude/skills/synced/ and ~/.config/opencode/service.json).
  mkPerSkillLinks = prefix:
    lib.listToAttrs (map (name: {
        name = "${prefix}/${name}";
        value = {
          source = "${skillRoot}/${name}";
        };
      })
      skillNames);
in {
  # Canonical read-only hub (~/.local/share/agent-skills -> /nix/store/...).
  xdg.dataFile."agent-skills".source = skillRoot;

  # 1. Claude Code AND VS Code Chat / Copilot:
  #    VS Code natively scans ~/.claude/skills (alongside ~/.agents/skills and
  #    ~/.copilot/skills). Linking only ~/.claude/skills/<name> feeds both
  #    Claude Code and VS Code Chat with zero duplicate skill entries while
  #    preserving Claude's cloud-synced ~/.claude/skills/synced/ directory.
  # 2. Antigravity:
  #    Global customization discovery reads ~/.gemini/config/skills.json
  #    (not ~/.gemini/antigravity/skills), pointing cleanly at the shared hub
  #    without touching ~/.gemini/config/plugins/.
  home.file =
    (mkPerSkillLinks ".claude/skills")
    // {
      ".gemini/config/skills.json".text = builtins.toJSON {
        entries = [
          {path = "~/.local/share/agent-skills";}
        ];
      };
    };

  # 3. OpenCode:
  #    Per-skill read-only links under ~/.config/opencode/skills/<name>,
  #    leaving ~/.config/opencode/service.json untouched.
  xdg.configFile = mkPerSkillLinks "opencode/skills";
}
