{
  lib,
  sources,
  runCommand,
}:
# Aggregates pinned upstream AI agent skill repositories (locked via
# pkgs/nvfetcher.toml -> pkgs/_sources/generated.nix) into one immutable,
# root-owned read-only directory under $out/share/agent-skills/<skill-name>.
#
# Keeping all sibling skills side-by-side preserves relative cross-skill links
# (e.g. xcode-build-fixer -> ../xcode-project-analyzer/SKILL.md), while
# bundling app-store-review from its repo root fixes the broken ../../ stub in
# upstream skills/app-store-review/SKILL.md.
runCommand "agent-skills"
  {
    meta = {
      description = "Curated read-only bundle of pinned AI agent skills";
      platforms = lib.platforms.all;
    };
  }
  ''
    out_dir="$out/share/agent-skills"
    mkdir -p "$out_dir"

    cp -r "${sources.skill-swift-testing.src}/swift-testing-expert" "$out_dir/swift-testing-expert"
    cp -r "${sources.skill-core-data.src}/core-data-expert" "$out_dir/core-data-expert"
    cp -r "${sources.skill-swift-concurrency.src}/skills/swift-concurrency" "$out_dir/swift-concurrency"
    cp -r "${sources.skill-swiftui.src}/skills/swiftui-expert-skill" "$out_dir/swiftui-expert-skill"
    cp -r "${sources.skill-mobile-security.src}/skills/mobile-security-skill" "$out_dir/mobile-security-skill"
    cp -r "${sources.skill-compose.src}/skills/compose-expert" "$out_dir/compose-expert"

    for s in \
      spm-build-analysis \
      xcode-build-benchmark \
      xcode-build-fixer \
      xcode-build-orchestrator \
      xcode-compilation-analyzer \
      xcode-project-analyzer; do
      cp -r "${sources.skill-xcode-build-opt.src}/skills/$s" "$out_dir/$s"
    done

    mkdir -p "$out_dir/app-store-review"
    cp "${sources.skill-app-store-review.src}/SKILL.md" "$out_dir/app-store-review/SKILL.md"
    cp -r "${sources.skill-app-store-review.src}/rules" "$out_dir/app-store-review/rules"
  ''
