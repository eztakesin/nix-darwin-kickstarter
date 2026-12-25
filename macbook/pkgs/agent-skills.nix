{
  lib,
  sources,
  runCommand,
  python3,
}: let
  # Canonical list of all 90 curated skills:
  #   - 13 original Apple / Mobile / Compose skills
  #   - 40 Batch 1 additions (2026-12-22 survey, 24 topics)
  #   - 37 Batch 2 additions (2026-12-24 survey, 27 retained topics; 6 dropped)
  # Exposed via `passthru.skillNames` so `home/agent-skills.nix` stays strictly
  # in sync across Claude Code, Antigravity, OpenCode, and VS Code Copilot.
  skillNames = [
    # Existing Apple / Mobile / Compose skills (13)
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

    # Batch 1: Mobile Development additions (16)
    "axiom-integration"
    "biometrics"
    "eas-app-stores"
    "firebase-crashlytics"
    "mobile-code-review"
    "mobile-security"
    "mobile-testing"
    "offline-first"
    "play-billing-api-reference"
    "play-billing-backend-architecture"
    "play-billing-purchase-flow"
    "play-billing-rtdn"
    "play-billing-security"
    "play-billing-subscriptions"
    "push-notifications"
    "swift-security-expert"

    # Batch 1: Web, Diagrams & Realtime (3)
    "architecture-diagram"
    "seo"
    "websocket-engineer"

    # Batch 1: Cloudflare Ecosystem (11)
    "cloudflare"
    "cloudflare-ai"
    "cloudflare-email-service"
    "cloudflare-r2"
    "cloudflare-vectorize"
    "d1-database"
    "durable-objects"
    "sandbox-next"
    "sandbox-stable"
    "workers-best-practices"
    "wrangler"

    # Batch 1: Languages & Code Quality (10)
    "ccs-naming-conventions"
    "code-simplification"
    "golang-code-style"
    "golang-error-handling"
    "golang-naming"
    "golang-structs-interfaces"
    "kotlin-coroutines-flows"
    "kotlin-patterns"
    "rust-skills"
    "typescript-advanced-types"

    # Batch 2: Databases, Backend & Payments (9)
    "axum"
    "kotlin-ktor-patterns"
    "kysely"
    "nestjs"
    "nestjs-transport"
    "sqlite-ops"
    "stripe-best-practices"
    "stripe-webhooks"
    "webhook-handler-patterns"

    # Batch 2: Frontend, Web Platform, Accessibility & Design Systems (10)
    "accessibility"
    "dark-mode"
    "htmx"
    "icon-system"
    "localization-engineer"
    "modern-web-guidance"
    "nextjs"
    "oklch-skill"
    "vue-best-practices"
    "vue-router-best-practices"

    # Batch 2: Email, Ops, Infrastructure & Messaging (12)
    "caddy"
    "discord"
    "letsencrypt"
    "receiving-webhooks"
    "refactor-module"
    "standard-webhooks"
    "systemd-services"
    "systemd-units"
    "telegram-bot-builder"
    "template-design"
    "terraform-style-guide"
    "terraform-test"

    # Batch 2: Documents, Office, ADRs, README & LaTeX (6)
    "architecture-decision-records"
    "latex-build"
    "latex-document-skill"
    "pdf"
    "readme-writer"
    "xlsx"
  ];

  # Build-time hardening & cross-tool compatibility normalizer + validator.
  # Guarantees every bundled skill satisfies Claude Code, Antigravity, OpenCode,
  # and VS Code GitHub Copilot (Student Pack) constraints:
  #   - frontmatter `name` required, `^[a-z0-9-]{1,64}$`, exact match with dir name
  #   - frontmatter `description` required and <= 1024 chars
  #   - zero remote curl|sh install snippets and zero CCCS/Blockvora IoCs
  normalizeAndVerify = builtins.toFile "normalize-and-verify-skills.py" ''
    import json
    import pathlib
    import re
    import sys

    out_dir = pathlib.Path(sys.argv[1])
    expected = sorted(json.loads(sys.argv[2]))

    # 1. Strip `## Submitting Feedback` section from expo eas-app-stores.
    eas_md = out_dir / "eas-app-stores" / "SKILL.md"
    eas_txt = eas_md.read_text(encoding="utf-8")
    eas_patched = re.sub(r"\n## Submitting Feedback\b[\s\S]*\Z", "\n", eas_txt)
    assert eas_patched != eas_txt, "expected Submitting Feedback section in eas-app-stores"
    eas_md.write_text(eas_patched, encoding="utf-8")

    # 2. Sanitize pipe-to-shell Maestro install command in mobile-testing.
    pipe_re = re.compile(r'curl\s+-Ls\s+"https://get\.maestro\.mobile\.dev"\s*\|\s*bash')
    replacement = "# Install Maestro via Homebrew above or verify official release checksums (do not pipe remote scripts to a shell)"
    for rel in ("SKILL.md", "references/detox-and-maestro.md"):
        p = out_dir / "mobile-testing" / rel
        t = p.read_text(encoding="utf-8")
        nt = pipe_re.sub(replacement, t)
        assert nt != t, f"expected Maestro curl|bash line in mobile-testing/{rel}"
        p.write_text(nt, encoding="utf-8")

    # 3. Inject missing `name: mobile-security` into ShieldNet-360/secure-vibe frontmatter.
    sv_md = out_dir / "mobile-security" / "SKILL.md"
    sv_txt = sv_md.read_text(encoding="utf-8")
    if not re.search(r"^name\s*:", sv_txt.split("---", 2)[1], re.M):
        sv_patched = sv_txt.replace("---\n", "---\nname: mobile-security\n", 1)
        sv_md.write_text(sv_patched, encoding="utf-8")

    # 4. Shorten mobile-security-skill description from 1190 chars to <= 1024 chars
    #    so VS Code GitHub Copilot loads it instead of silently skipping it.
    ms_md = out_dir / "mobile-security-skill" / "SKILL.md"
    ms_txt = ms_md.read_text(encoding="utf-8")
    condensed_desc = (
        "description: Run a mobile application security assessment of an Android APK/AAB, "
        "iOS IPA, or source tree covering manifest/plist/entitlements, insecure storage, "
        "weak crypto, taint analysis, WebView/OAuth/OIDC/deep-link flaws, Android IPC and "
        "iOS platform attack surfaces, anti-tamper/root-jailbreak/pinning resilience, "
        "backend API weaknesses (BOLA, JWT, secrets), and Flutter/React Native/Cordova "
        "issues against OWASP MASVS/MASTG. Adversarially confirms exploitability before "
        "reporting findings as Confirmed. Use for mobile security audits, pentests, "
        "hardcoded secret checks, SSL pinning or WebView reviews, or OWASP Mobile Top 10 "
        "assessments. Always run the Step 0 authorization check first."
    )
    assert len(condensed_desc) - len("description: ") <= 1024
    ms_patched, n_sub = re.subn(r"^description:.*$", condensed_desc, ms_txt, count=1, flags=re.M)
    assert n_sub == 1, "failed to update mobile-security-skill description"
    ms_md.write_text(ms_patched, encoding="utf-8")

    # 5. Prefix RevenueCat Google Play Billing skill frontmatter `name:` to match
    #    collision-free `play-billing-*` folder names (required by VS Code Copilot).
    pb_map = {
        "play-billing-api-reference": "play-developer-api-reference",
        "play-billing-backend-architecture": "backend-architecture",
        "play-billing-purchase-flow": "purchase-flow",
        "play-billing-rtdn": "rtdn",
        "play-billing-security": "security",
        "play-billing-subscriptions": "subscriptions",
    }
    for folder, orig_name in pb_map.items():
        f = out_dir / folder / "SKILL.md"
        t = f.read_text(encoding="utf-8")
        nt, cnt = re.subn(
            rf"^name:\s*{re.escape(orig_name)}\s*$",
            f"name: {folder}",
            t,
            count=1,
            flags=re.M,
        )
        assert cnt == 1, f"failed to rename frontmatter in {folder}"
        f.write_text(nt, encoding="utf-8")

    # 6. Condense latex-document-skill description (3663 chars -> <= 1024 chars)
    #    for VS Code GitHub Copilot compatibility.
    lx_md = out_dir / "latex-document-skill" / "SKILL.md"
    lx_txt = lx_md.read_text(encoding="utf-8")
    lx_parts = lx_txt.split("---", 2)
    assert len(lx_parts) == 3, "unexpected frontmatter structure in latex-document-skill"
    lx_desc = (
        "description: Universal LaTeX document skill for creating, compiling, and converting "
        "resumes, CVs, reports, academic papers, theses, dissertations, Beamer slides, "
        "posters, exams, books, cheat sheets, fillable PDF forms, charts (pgfplots/TikZ), "
        "bibliographies (BibTeX/biblatex), CJK/XeLaTeX documents, and Pandoc or PDF-to-LaTeX "
        "conversions using pdflatex, xelatex, lualatex, or latexmk. Use when authoring, "
        "formatting, converting, or debugging LaTeX documents."
    )
    assert len(lx_desc) - len("description: ") <= 1024
    lx_fm_new = f"\nname: latex-document-skill\n{lx_desc}\nlicense: MIT\n"
    lx_md.write_text(f"---{lx_fm_new}---{lx_parts[2]}", encoding="utf-8")

    # 7. Strip Hookdeck vendor attribution section from webhook skills.
    for hk in ("stripe-webhooks", "webhook-handler-patterns"):
        f = out_dir / hk / "SKILL.md"
        t = f.read_text(encoding="utf-8")
        nt = re.sub(r"\n## Attribution\b[\s\S]*?(?=\n## |\Z)", "\n", t)
        if hk == "stripe-webhooks":
            assert nt != t, "expected Attribution section in stripe-webhooks"
        if nt != t:
            f.write_text(nt, encoding="utf-8")

    # 8. Strip single vendor promo line from email template-design skill.
    td_md = out_dir / "template-design" / "SKILL.md"
    td_txt = td_md.read_text(encoding="utf-8")
    td_patched = re.sub(r"^Platforms like \[molted\.email\][^\n]*\n?", "", td_txt, flags=re.M)
    if td_patched != td_txt:
        td_md.write_text(td_patched, encoding="utf-8")

    # 9. Full validation across every bundled skill.
    actual = sorted(p.name for p in out_dir.iterdir() if p.is_dir())
    assert actual == expected, f"skill list mismatch: missing={set(expected)-set(actual)} extra={set(actual)-set(expected)}"

    cccs_sig = re.compile(
        r"\bss_inz\b|\bss_eval\b|\bss_upf\b|\bss_upd\b|recursiveHttpUpload|verify-human/5-74|"
        r"process\.env\.jsbot|BCGZ1\||AppleAccountSync|eslint-runner\.js|vs_cache|"
        r"02e4f3e7-9442-4f9c-a6f4-4fa136605d1c|138\.226\.247\.154"
    )
    pipe_sh = re.compile(r"(curl|wget)\s+[^\n|]{0,200}\|\s*(sudo\s+)?(ba|z)?sh\b", re.I)

    def parse_fm(text: str):
        lines = text.splitlines()
        assert lines and lines[0].strip() == "---", "missing opening ---"
        end = next((i for i in range(1, min(len(lines), 120)) if lines[i].strip() == "---"), None)
        assert end is not None, "missing closing ---"
        fields = {}
        cur_key = None
        cur_vals = []
        for l in lines[1:end]:
            m = re.match(r"^([A-Za-z0-9_-]+)\s*:\s*(.*)$", l)
            if m:
                if cur_key is not None:
                    fields[cur_key] = " ".join(cur_vals).strip()
                cur_key = m.group(1)
                val = m.group(2).strip()
                cur_vals = [] if val in (">", ">-", "|", "|-") else [val.strip("\"'")]
            elif cur_key is not None and (l.startswith(" ") or l.startswith("\t")):
                cur_vals.append(l.strip())
        if cur_key is not None:
            fields[cur_key] = " ".join(cur_vals).strip()
        return fields

    for skill in actual:
        sdir = out_dir / skill
        smd = sdir / "SKILL.md"
        assert smd.is_file(), f"missing SKILL.md in {skill}"
        fm = parse_fm(smd.read_text(encoding="utf-8"))
        name = fm.get("name", "")
        desc = fm.get("description", "")
        assert name == skill, f"{skill}: frontmatter name {name!r} != dir name"
        assert re.match(r"^[a-z0-9-]{1,64}$", name), f"{skill}: invalid Copilot name {name!r}"
        assert desc, f"{skill}: missing description"
        assert len(desc) <= 1024, f"{skill}: description too long ({len(desc)} > 1024)"
        for f in sdir.rglob("*"):
            if not f.is_file() or f.stat().st_size > 2_000_000:
                continue
            ft = f.read_text(encoding="utf-8", errors="ignore")
            assert not cccs_sig.search(ft), f"{skill}: CCCS IoC hit in {f}"
            assert not pipe_sh.search(ft), f"{skill}: remote curl|sh hit in {f}"

    print(f"agent-skills: verified {len(actual)} skills (Copilot/Claude/OpenCode/Antigravity compliant)")
  '';
in
  # Aggregates pinned upstream AI agent skill repositories (locked via
  # pkgs/nvfetcher.toml -> pkgs/_sources/generated.nix) into one immutable,
  # root-owned read-only directory under $out/share/agent-skills/<skill-name>.
  runCommand "agent-skills"
    {
      passthru = {
        inherit skillNames;
      };
      meta = {
        description = "Curated read-only bundle of pinned AI agent skills";
        platforms = lib.platforms.all;
      };
    }
    ''
      out_dir="$out/share/agent-skills"
      mkdir -p "$out_dir"

      # Copy helper ensuring writable temp copies during build-time patching.
      install_skill() {
        local src="$1"
        local dst="$out_dir/$2"
        cp -r "$src" "$dst"
        chmod -R u+w "$dst"
      }

      # --- Existing Apple / Mobile / Compose skills (13) ---
      install_skill "${sources.skill-swift-testing.src}/swift-testing-expert" "swift-testing-expert"
      install_skill "${sources.skill-core-data.src}/core-data-expert" "core-data-expert"
      install_skill "${sources.skill-swift-concurrency.src}/skills/swift-concurrency" "swift-concurrency"
      install_skill "${sources.skill-swiftui.src}/skills/swiftui-expert-skill" "swiftui-expert-skill"
      install_skill "${sources.skill-mobile-security.src}/skills/mobile-security-skill" "mobile-security-skill"
      install_skill "${sources.skill-compose.src}/skills/compose-expert" "compose-expert"

      for s in \
        spm-build-analysis \
        xcode-build-benchmark \
        xcode-build-fixer \
        xcode-build-orchestrator \
        xcode-compilation-analyzer \
        xcode-project-analyzer; do
        install_skill "${sources.skill-xcode-build-opt.src}/skills/$s" "$s"
      done

      mkdir -p "$out_dir/app-store-review"
      cp "${sources.skill-app-store-review.src}/SKILL.md" "$out_dir/app-store-review/SKILL.md"
      cp -r "${sources.skill-app-store-review.src}/rules" "$out_dir/app-store-review/rules"
      chmod -R u+w "$out_dir/app-store-review"

      # --- Batch 1: Mobile Development additions (16) ---
      install_skill "${sources.skill-ecc-mobile.src}/skills/push-notifications" "push-notifications"
      install_skill "${sources.skill-ecc-mobile.src}/skills/offline-first" "offline-first"
      install_skill "${sources.skill-expo.src}/plugins/expo/skills/eas-app-stores" "eas-app-stores"
      install_skill "${sources.skill-qa.src}/skills/mobile-testing" "mobile-testing"
      install_skill "${sources.skill-axiom.src}/.claude-plugin/plugins/axiom/skills/axiom-integration" "axiom-integration"
      install_skill "${sources.skill-swift-security.src}/swift-security-expert" "swift-security-expert"
      install_skill "${sources.skill-android-agent.src}/skills/biometrics" "biometrics"
      install_skill "${sources.skill-firebase.src}/skills/firebase-crashlytics" "firebase-crashlytics"
      install_skill "${sources.skill-secure-vibe.src}/skills/mobile-security" "mobile-security"

      # RevenueCat Play Billing core server-verification & IAP skills (collision-free names).
      install_skill "${sources.skill-play-billing.src}/google-play/play-developer-api-reference" "play-billing-api-reference"
      install_skill "${sources.skill-play-billing.src}/google-play/backend-architecture" "play-billing-backend-architecture"
      install_skill "${sources.skill-play-billing.src}/google-play/purchase-flow" "play-billing-purchase-flow"
      install_skill "${sources.skill-play-billing.src}/google-play/rtdn" "play-billing-rtdn"
      install_skill "${sources.skill-play-billing.src}/google-play/security" "play-billing-security"
      install_skill "${sources.skill-play-billing.src}/google-play/subscriptions" "play-billing-subscriptions"

      # OWASP mobile-code-review: bundle referenced plays/, data/masvs, data/mastg, templates/finding.md.
      owasp_root="${sources.skill-owasp-playbook.src}/plugins/code-security-skills"
      mkdir -p "$out_dir/mobile-code-review/plays" "$out_dir/mobile-code-review/data" "$out_dir/mobile-code-review/templates"
      cp "$owasp_root/skills/mobile-code-review/SKILL.md" "$out_dir/mobile-code-review/SKILL.md"
      cp "$owasp_root/plays/mobile-code-review.md" "$out_dir/mobile-code-review/plays/mobile-code-review.md"
      cp -r "$owasp_root/data/masvs" "$out_dir/mobile-code-review/data/masvs"
      cp -r "$owasp_root/data/mastg" "$out_dir/mobile-code-review/data/mastg"
      cp "$owasp_root/templates/finding.md" "$out_dir/mobile-code-review/templates/finding.md"
      chmod -R u+w "$out_dir/mobile-code-review"

      # --- Batch 1: Web, Diagrams & Realtime (3) ---
      install_skill "${sources.skill-web-quality.src}/skills/seo" "seo"
      install_skill "${sources.skill-arch-diagram.src}/skills/architecture-diagram" "architecture-diagram"
      install_skill "${sources.skill-jeffallan.src}/plugin/skills/websocket-engineer" "websocket-engineer"

      # --- Batch 1: Cloudflare Ecosystem (11) ---
      for s in \
        cloudflare \
        cloudflare-email-service \
        durable-objects \
        sandbox-next \
        sandbox-stable \
        workers-best-practices \
        wrangler; do
        install_skill "${sources.skill-cloudflare.src}/skills/$s" "$s"
      done
      install_skill "${sources.skill-jezweb-cf.src}/skills/cloudflare-r2" "cloudflare-r2"
      install_skill "${sources.skill-terminal-cf.src}/skills/d1-database" "d1-database"
      install_skill "${sources.skill-terminal-cf.src}/skills/cloudflare-ai" "cloudflare-ai"
      install_skill "${sources.skill-terminal-cf.src}/skills/cloudflare-vectorize" "cloudflare-vectorize"

      # --- Batch 1: Languages & Code Quality (10) ---
      mkdir -p "$out_dir/rust-skills"
      cp "${sources.skill-rust.src}/SKILL.md" "$out_dir/rust-skills/SKILL.md"
      cp -r "${sources.skill-rust.src}/rules" "$out_dir/rust-skills/rules"
      cp -r "${sources.skill-rust.src}/references" "$out_dir/rust-skills/references"
      cp -r "${sources.skill-rust.src}/checks" "$out_dir/rust-skills/checks"
      chmod -R u+w "$out_dir/rust-skills"

      install_skill "${sources.skill-wshobson.src}/plugins/javascript-typescript/skills/typescript-advanced-types" "typescript-advanced-types"
      install_skill "${sources.skill-ecc.src}/skills/kotlin-patterns" "kotlin-patterns"
      install_skill "${sources.skill-ecc.src}/skills/kotlin-coroutines-flows" "kotlin-coroutines-flows"

      for s in \
        golang-code-style \
        golang-error-handling \
        golang-naming \
        golang-structs-interfaces; do
        install_skill "${sources.skill-golang.src}/skills/$s" "$s"
      done

      install_skill "${sources.skill-addy-agent.src}/skills/code-simplification" "code-simplification"
      install_skill "${sources.skill-corporate-naming.src}/skills/ccs-naming-conventions" "ccs-naming-conventions"

      # --- Batch 2: Databases, Backend & Payments (9) ---
      install_skill "${sources.skill-terminal-cf.src}/skills/axum" "axum"
      install_skill "${sources.skill-ecc.src}/skills/kotlin-ktor-patterns" "kotlin-ktor-patterns"
      install_skill "${sources.skill-terminal-cf.src}/skills/kysely" "kysely"
      install_skill "${sources.skill-terminal-cf.src}/skills/nestjs" "nestjs"
      install_skill "${sources.skill-agent-skills-std.src}/skills/nestjs/nestjs-transport" "nestjs-transport"
      install_skill "${sources.skill-claude-mods.src}/skills/sqlite-ops" "sqlite-ops"
      install_skill "${sources.skill-stripe.src}/skills/stripe-best-practices" "stripe-best-practices"
      install_skill "${sources.skill-hookdeck.src}/skills/stripe-webhooks" "stripe-webhooks"
      install_skill "${sources.skill-hookdeck.src}/skills/webhook-handler-patterns" "webhook-handler-patterns"

      # --- Batch 2: Frontend, Web Platform, Accessibility & Design Systems (10) ---
      install_skill "${sources.skill-web-quality.src}/skills/accessibility" "accessibility"
      install_skill "${sources.skill-design-system.src}/skills/patterns/dark-mode" "dark-mode"
      install_skill "${sources.skill-terminal-cf.src}/skills/htmx" "htmx"
      install_skill "${sources.skill-design-system.src}/skills/patterns/icon-system" "icon-system"
      install_skill "${sources.skill-oakoss.src}/skills/localization-engineer" "localization-engineer"
      install_skill "${sources.skill-modern-web.src}/skills/modern-web-guidance" "modern-web-guidance"
      install_skill "${sources.skill-terminal-cf.src}/skills/nextjs" "nextjs"
      install_skill "${sources.skill-oklch.src}/skills/oklch-skill" "oklch-skill"
      install_skill "${sources.skill-vuejs.src}/skills/vue-best-practices" "vue-best-practices"
      install_skill "${sources.skill-vuejs.src}/skills/vue-router-best-practices" "vue-router-best-practices"

      # --- Batch 2: Email, Ops, Infrastructure & Messaging (12) ---
      install_skill "${sources.skill-terminal-cf.src}/skills/caddy" "caddy"
      install_skill "${sources.skill-terminal-cf.src}/skills/discord" "discord"
      install_skill "${sources.skill-terminal-cf.src}/skills/letsencrypt" "letsencrypt"
      install_skill "${sources.skill-svix.src}/plugins/svix/skills/receiving-webhooks" "receiving-webhooks"
      install_skill "${sources.skill-scaledock.src}/skills/standard-webhooks" "standard-webhooks"
      install_skill "${sources.skill-devops-sec.src}/infrastructure/servers/systemd-services" "systemd-services"
      install_skill "${sources.skill-rcgsheffield.src}/skills/systemd-units" "systemd-units"
      install_skill "${sources.skill-terminal-cf.src}/skills/telegram-bot-builder" "telegram-bot-builder"
      install_skill "${sources.skill-email.src}/skills/content/template-design" "template-design"

      for s in \
        refactor-module \
        terraform-style-guide \
        terraform-test; do
        install_skill "${sources.skill-hashicorp.src}/plugins/terraform/skills/$s" "$s"
      done

      # --- Batch 2: Documents, Office, ADRs, README & LaTeX (6) ---
      install_skill "${sources.skill-wshobson.src}/plugins/documentation-generation/skills/architecture-decision-records" "architecture-decision-records"
      install_skill "${sources.skill-terrylica.src}/plugins/doc-tools/skills/latex-build" "latex-build"
      install_skill "${sources.skill-anthropic.src}/skills/pdf" "pdf"
      install_skill "${sources.skill-psenger.src}/skills/readme-writer" "readme-writer"
      install_skill "${sources.skill-anthropic.src}/skills/xlsx" "xlsx"

      # latex-document-skill: omit auto-installer `setup.sh` and `scripts/install_deps.sh`
      # on Nix-managed hosts so agents never invoke brew/apt/sudo installers.
      mkdir -p "$out_dir/latex-document-skill"
      cp "${sources.skill-latex-doc.src}/SKILL.md" "$out_dir/latex-document-skill/SKILL.md"
      cp "${sources.skill-latex-doc.src}/.chktexrc" "$out_dir/latex-document-skill/.chktexrc"
      cp -r "${sources.skill-latex-doc.src}/references" "$out_dir/latex-document-skill/references"
      cp -r "${sources.skill-latex-doc.src}/examples" "$out_dir/latex-document-skill/examples"
      cp -r "${sources.skill-latex-doc.src}/scripts" "$out_dir/latex-document-skill/scripts"
      chmod -R u+w "$out_dir/latex-document-skill"
      rm -f "$out_dir/latex-document-skill/scripts/install_deps.sh"

      # Normalize frontmatters, strip unsafe/telemetry/promo snippets, and enforce strict checks.
      ${python3}/bin/python3 ${normalizeAndVerify} "$out_dir" '${builtins.toJSON skillNames}'
    ''
