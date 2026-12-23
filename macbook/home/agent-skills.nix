{
  lib,
  my,
  ...
}: let
  # Single immutable source of truth built by pkgs/agent-skills.nix from
  # nvfetcher-pinned upstream repos (update manually via `just update-skills`).
  skillRoot = "${my.pkgs.agent-skills}/share/agent-skills";
  skillNames = my.pkgs.agent-skills.passthru.skillNames;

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

  # Cross-tool skill wiring (zero duplicates, zero runtime state conflicts):
  # 1. Claude Code AND VS Code GitHub Copilot (Student Pack):
  #    VS Code natively discovers ~/.claude/skills (alongside ~/.agents/skills and
  #    ~/.copilot/skills) with `chat.useAgentSkills = true` (home/core.nix).
  #    Linking only ~/.claude/skills/<name> feeds both Claude Code and VS Code
  #    Copilot once (no duplicates) while preserving ~/.claude/skills/synced/.
  # 2. Antigravity:
  #    Reads ~/.gemini/config/skills.json pointing at ~/.local/share/agent-skills,
  #    leaving ~/.gemini/config/plugins/ untouched.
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
