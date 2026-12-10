# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

This is a **claudecode plugin skill** for enterprise-grade Java code review and report-driven fixing. It provides 15-dimension comprehensive analysis with 4 review modes (fast/standard/deep/security), supports incremental and stock review types, and can use review reports as input for a controlled fix stage.

**Important**: This repository intentionally uses **skill-only entry points** plus dedicated sub-agents. Claude Code can invoke the skills explicitly via `/cc-code-reviewer:cc-code-reviewer` for scan, `/cc-code-reviewer:cc-code-ignore` for scan ignore-rule maintenance, and `/cc-code-reviewer:cc-code-fixer` for fix.

- **Multi-language support**: supports Java, the frontend family (React, Vue 2.x, Vue 3.x, Node.js, TypeScript, JavaScript), and Python (Django, FastAPI, generic Python). The unified entry `/cc-code-reviewer:cc-code-reviewer` auto-routes by language detection; mixed repos require the user to pick one language. The frontend path uses a language-neutral shared kernel (`scripts/core/`) plus a frontend adapter (`scripts/languages/frontend/`) and sub-agent (`agents/cc-code-reviewer-frontend.md`); the Python path uses the same kernel plus a Python adapter (`scripts/languages/python/`) and sub-agent (`agents/cc-code-reviewer-python.md`). Vue 2/3 and React signals coexist (common in monorepos) Vue wins arbitration; Vue2 legacy projects receive stronger Vue2-specific review rules. See `docs/superpowers/specs/2026-06-23-multi-language-reviewer-design.md`.

- **Three-agent plugin compatibility (v1.5.0)**: the same Git repository can be installed by Claude Code, Codex CLI/Desktop, and ZCode. All three native manifests discover root `skills/`, which is the single authoritative workflow. Each Skill selects the adapter from the current host identity and resolves `PLUGIN_ROOT` from its own resource location; it never guesses from installed tools or cwd. Shared logic uses `RUNTIME_ID`, `PLUGIN_ROOT`, `MODEL_PROFILE`, `INTERACT`, and `DISPATCH_AGENT`; it does not use `${CLAUDE_PLUGIN_ROOT}`, Claude `subagent_type`, or concrete model IDs. Version truth lives in `VERSION`; versioned plugin manifests must match it, while the Codex marketplace index resolves version through its local source.

## Architecture

### Overview

```mermaid
flowchart TD
    User["User / Claude Code session"]
    ReviewSkill["Scan Skill<br/>skills/cc-code-reviewer/SKILL.md"]
    IgnoreSkill["Ignore Skill<br/>skills/cc-code-ignore/SKILL.md"]
    IgnoreRules["Project ignore rules<br/>.cc-code-reviewer/ignore/issues.yml"]
    FixSkill["Fix Skill<br/>skills/cc-code-fixer/SKILL.md"]
    ReviewAgent["Scan Agent<br/>agents/cc-code-reviewer.md"]
    Reports["Review reports<br/>Markdown / Feishu Doc / Feishu Base"]
    FixReports["Fix reports<br/>Markdown / Feishu Doc / Base writeback"]
    Lark["lark-cli<br/>lark-doc / lark-base"]
    DirectFix["Direct fix route<br/>repair / test / verify"]
    OptionalSuperpowers["Optional Superpowers route<br/>brainstorming / subagent-driven-development"]

    subgraph ScanPhase["Scan phase"]
      ReviewSkill --> ScanScripts["core/ + languages/ scripts<br/>project / branches / stack / code intelligence / batch plans"]
      IgnoreRules -.read.-> ReviewSkill
      ScanScripts -->|"small repo"| ReviewAgent
      ReviewAgent --> Reports
      BatchMerge["Batch merge<br/>dedup + aggregate"]
      ReviewSkill -->|"large repo"| BatchAgents["Batch Agents<br/>parallel scan"]
      BatchAgents --> BatchMerge
      BatchMerge --> Reports
    end

    subgraph IgnorePhase["Ignore maintenance"]
      Reports --> IgnoreSkill
      IgnoreSkill --> IgnoreRules
    end

    subgraph FixPhase["Fix phase"]
      Reports --> FixSkill
      FixSkill --> FixScripts["core/ fix scripts<br/>local input / capabilities / workspace / metadata"]
      FixScripts --> DirectFix
      FixScripts -.available + selected.-> OptionalSuperpowers
      DirectFix --> FixReports
      OptionalSuperpowers --> FixReports
    end

    User --> ReviewSkill
    User --> IgnoreSkill
    User --> FixSkill
    Reports -.optional upload/read.-> Lark
    FixReports -.optional create/writeback.-> Lark
```

### Key Responsibilities

**Main Skill (`skills/cc-code-reviewer/SKILL.md`)**:
- Pre-scan: project detection → branch detection → project scan → jdtls/code-intelligence detection → lark-cli detection
- Reads `.cc-code-reviewer/ignore/issues.yml` after pre-scan and injects AI-readable skip rules into the scan agent
- Interactive mode: Collect user config via INTERACT after pre-scan: review mode → model → report handling → review entry → scope → optional stock strategy → optional batch selection/concurrency → final confirmation
- Batch mode: Auto-triggered only when the confirmed stock-review scope has `estimated_tokens > 1000000`; uses deterministic planner scripts, dispatches parallel sub-agents, gates merge on current-run batch status, and reports included/leftover batches
- Maven large-repo mode: after the confirmed Maven multi-module scope exceeds 1M estimated tokens and the user selects `module-sequential` or `ai-planned`, creates `.cc-code-reviewer/runs/{RUN_ID}` with atomic module/directory batches, status files, resumable execution, and staged/full merge reports
- File batch mode: for Maven single-module, Gradle, or unknown Java projects when `BATCH_MODE=true`, uses `languages/java/plan-file-batches.sh` and `file-token-batching`
- Feishu upload: after the review sub-agent returns the local report file (single-agent mode) or after batch merge (batch mode), the main skill performs all Feishu cloud-doc / bitable uploads per `FEISHU_UPLOAD_OPTION`; sub-agents never upload to Feishu
- **Never** execute code review itself

**Review Agent (`agents/cc-code-reviewer.md`)**:
- Execute actual code review with injected parameters
- Apply project ignore rules before generating the final issue list, and disclose matched rules / filtered issue counts
- In Maven large-repo batches, read `BATCH_PLAN_PATH`, keep formal findings inside `scan_roots`, and use `jdtls-lsp` semantic queries when `SEMANTIC_LEVEL=jdtls-lsp`
- Generate structured report
- Save local Markdown report only; never upload to Feishu (the main skill handles all Feishu uploads)
- **Never** interact with user via INTERACT

**Ignore Skill (`skills/cc-code-ignore/SKILL.md`)**:
- Read a scan issue list from Feishu Base or local Markdown
- Let the user specify issue numbers only as temporary selectors
- Write representative AI instruction rules to `.cc-code-reviewer/ignore/issues.yml`
- **Never** store transient report issue numbers in the ignore file

**Fix Skill (`skills/cc-code-fixer/SKILL.md`)**:
- Normalize fix input from local Markdown, Feishu Doc, or Feishu Base
- Preflight: project detection → branch detection → project scan → lark-cli detection → optional Superpowers capability detection
- Collect confirmed issue scope and output target via INTERACT
- Execute the default direct-fix route itself after user confirmation
- Show the Superpowers route only when the required skills are installed and the user selects it

### Execution Contract (Highest Priority)

These rules **must** be strictly followed:

1. **Pre-scan before interaction**: Execute scan/fix preflight scripts first, collect environment data
2. **Summary before questions**: Output a preflight summary once, only after the required scripts complete
3. **Structured interaction**: In interactive mode, use INTERACT for each step separately
4. **Scan stays interactive**: Scan and Fix stages both require structured human confirmation.
5. **No text replacement**: Never use plain text questions to replace INTERACT steps
6. **Never skip summary**: Even if all parameters provided, always show pre-scan summary
7. **Fix stage honors confirmed scope**: `cc-code-fixer` must only repair the confirmed issue set
8. **Fix stage defaults to direct repair**: Superpowers is optional and only appears when installed; no dedicated fix sub-agent is used
9. **Ignore stores problem classes**: `cc-code-ignore` writes AI-readable same-kind skip rules, not report issue numbers

## File Structure

```
skills/cc-code-reviewer/SKILL.md    # Main skill definition (entry point)
skills/cc-code-ignore/SKILL.md      # Scan ignore-rule maintenance skill
skills/cc-code-fixer/SKILL.md       # Fix-stage skill definition
agents/cc-code-reviewer.md          # Sub agent for review execution
runtime/                            # Three-agent runtime adapters (v1.5.0)
  ├── contract.md                   # Platform-neutral runtime contract
  ├── claude-code.md                # INTERACT / Claude Agent mapping
  ├── codex.md                      # Codex interaction / subagent mapping
  └── zcode.md                      # ZCode interaction / subagent mapping
.claude-plugin/                     # Claude Code manifest + marketplace
.codex-plugin/                      # Codex native manifest
.zcode-plugin/                      # ZCode native manifest
.agents/plugins/                    # Codex Git Marketplace manifest
VERSION                             # Single source of truth for plugin version
references/
  ├── security/
  │   ├── enterprise-security-framework.md # Cross-language enterprise Security mode contract
  │   ├── upstream/                       # OWASP 离线不可变快照（ASVS/Top10/API/NodeCS + manifest/SHA256SUMS/NOTICE）
  │   ├── catalog/                        # Node Security Control Catalog（node-security-controls.json + profiles + schema）
  │   └── control-catalog.md              # Catalog 人类可读说明（ID 注册表/信号词表/状态封闭集/维护流程）
  ├── languages/
  │   ├── java/
  │   │   └── review-framework.md     # Java 15 dimensions definition + mode matrix
  │   ├── frontend/
  │   │   └── review-framework.md     # Frontend 12 dimensions (independent set; dim 12 design-system deep-only)
  │   └── python/
  │       └── review-framework.md     # Python 12 dimensions (Django + FastAPI + generic; independent set)
  ├── report-format.md                # Report output format specification
  ├── feishu-integration.md           # Feishu upload operation reference
  ├── ignore-workflow.md              # Project-level ignore rule format and workflow
  ├── fix-workflow.md                 # Fix-stage workflow contract
  ├── fix-report-format.md            # Fix report output format
  ├── fix-feishu-integration.md       # Fix-stage Feishu read/write contract
  └── examples.md                     # Complete example dialogues
scripts/
  ├── core/                              # Language-neutral shared kernel (no phase numbering)
  │   ├── lib/                            # 发现内核（共享库）：发现指纹与块解析的唯一实现
  │   │   ├── common.sh                   # 共享 shell 助手（sha256 三级回退链）
  │   │   └── CCR/Findings.pm             # 发现块共享 Perl 模块（边界/归一化/维度/路径口径/指纹）
  │   ├── detect-project.sh              # Project identification
  │   ├── detect-branches.sh             # Branch detection (+ git >= 2.41 version preflight warning)
  │   ├── switch-branch.sh               # Branch switching
  │   ├── detect-lark-plugin.sh          # lark-cli detection
  │   ├── preview-recent-commits.sh      # Recent commit preview for incremental scope choices
  │   ├── prepare-incremental.sh         # Incremental review preparation
  │   ├── prepare-review-input.sh        # Immutable review input snapshot (secret-path force-exclusion)
  │   ├── prepare-review-context.sh      # Structural review units from immutable selected input
  │   ├── prepare-semantic-groups.sh     # Deterministic incremental semantic-group sidecar from review-input metadata
  │   ├── read-review-background.sh      # Requirements/spec file → review background (1 MiB raw cap, 8000-char truncation, fail-open BACKGROUND_* contract)
  │   ├── detect-fix-input.sh            # Local Markdown fix input path validation
  │   ├── detect-superpowers.sh          # Optional Superpowers capability detection
  │   ├── prepare-fix-workspace.sh       # Fix branch/worktree preparation
  │   ├── collect-fix-metadata.sh        # Fix completion time, branch, and git user
  │   ├── detect-language.sh             # Language detection dispatcher
  │   ├── decide-batch-mode.sh            # Current-scope batch/step-4B gate
  │   ├── estimate-review-minutes.sh     # Deterministic review time estimation
  │   ├── validate-scope.sh              # Scope path boundary validation (reserved)
  │   ├── validate-plugin-manifests.sh   # Three-platform plugin manifest validator (v1.5.0)
  │   ├── validate-resume-input.sh       # Resume admission gate for frozen RUN_DIR inputs
  │   ├── plan-file-batches.sh           # Language-neutral file-token batch planner
  │   ├── plan-review-units.sh           # Conservative cross-file review units
  │   ├── resolve-review-rules.sh         # Project review-rule resolver (emits additive filetype_checklists)
  │   ├── filetype-rule-map.json         # Ordered pattern → checklist slug map for 文件类型专项清单
  │   ├── relocate-findings.sh            # Cross-file finding re-filing (evidence-unique-match relocation, fail-open)
  │   ├── merge-batch-results.sh         # Batch result merge (dedup + coverage)
  │   ├── mark-repeat-findings.sh        # Incremental repeat-finding marker (（上轮已报） suffix, path+dimension+IoU)
  │   ├── compare-review-reports.sh     # Cross-round report compare (new/persisting/resolved/not_reviewed, fingerprint identity)
  │   ├── export-sarif.sh                # SARIF v2.1.0 export (P0→error/P1→warning/else note, dedup-parity fingerprints)
  │   ├── validate-security-upstream.sh  # Runtime offline upstream hash/manifest/SHA256SUMS integrity gate
  │   ├── validate-security-control-catalog.sh    # Catalog fail-closed 校验（stdout 单行契约 + ERROR_SECURITY_CATALOG_*）
  │   ├── resolve-security-controls.sh            # Security 适用控制解析（冻结输入信号 → security-controls.json）
  │   └── validate-security-report.sh             # Security 报告控制台账确定性校验（对账/封闭状态/映射比对）
  │   └── show-batch-status.sh           # User-visible batch status and dynamic execution plan
  ├── languages/
  │   ├── java/                          # Java-specific scripts
  │   │   ├── project-scan.sh            # Java project structure scan (Maven/Gradle/stack)
  │   │   ├── detect-code-intelligence.sh # jdtls-lsp detection
  │   │   ├── collect-source-files.sh     # Java production source manifest
  │   │   ├── plan-large-batches.sh      # Maven multi-module stock batch planner
  │   │   └── plan-file-batches.sh       # Java file-token batch planner (delegates to core/)
  │   └── frontend/                      # Frontend-specific scripts
  │       ├── scan-project.sh            # Frontend PROFILE_SCHEMA scan
  │       ├── detect-code-intelligence.sh # typescript-lsp detection
  │       ├── collect-source-files.sh    # Production source file manifest
  │       ├── filter-source-manifest.sh  # Selected src-directory manifest filter
  │       ├── detect-project.sh          # Frontend project type detection
  │       └── prepare-security-surface.sh # Node 攻击面候选索引（仅导航，非发现清单；selected-only，脱敏，字节稳定）
  │   └── python/                        # Python-specific scripts
  │       ├── scan-project.sh            # Python PROFILE_SCHEMA scan
  │       ├── detect-code-intelligence.sh # pyright/pylsp/jedi detection
  │       ├── collect-source-files.sh    # Production source file manifest
  │       ├── filter-source-manifest.sh  # Selected directory manifest filter
  │       └── detect-project.sh          # Python project type detection
```

## Common Development Tasks

### Running The Full Test Suite

Run this before handing off changes:

```bash
# 禁止用管道接 run_all.sh 输出（如 | tail / | head），会吞掉失败退出码。
# 要看末尾输出请重定向到文件：
bash tests/run_all.sh > /tmp/test.log 2>&1; echo $?; tail /tmp/test.log
```

The suite runs every `tests/test_*.sh` file and then `git diff --check`. It covers:
- `core/detect-project.sh`: local path detection and missing-path failures
- `core/detect-branches.sh` / `core/switch-branch.sh`: branch discovery, clean local checkout, dirty local workspace protection, git >= 2.41 version preflight warning (stderr `WARN_GIT_VERSION=`, fail-open)
- `languages/java/project-scan.sh`: Maven multi-module scans, module paths with spaces, unknown-project line counts
- `core/detect-lark-plugin.sh`: lark-cli detection output contract
- `core/preview-recent-commits.sh`: recent commit preview for incremental INTERACT choices
- `core/prepare-incremental.sh`: incremental diff ranges that include the root commit
- `core/prepare-review-input.sh`: immutable selected/excluded input, Git refs and content fingerprints, secret-path force-exclusion (`.env` family with env-only template exemption (a template under another secret rule, e.g. `.ssh/**`, stays excluded), `.ssh/**`, id_* keys, netrc/npmrc/pypirc/dockercfg → `exclude_reason=secret-path` at the highest precedence, rename old_path checked, never re-included by manifest)
- `core/prepare-review-context.sh`: derives name-independent structural review units from the same immutable selected input; it never classifies security findings
- `core/decide-batch-mode.sh`: current-scope size gate; small Maven multi-module reviews skip step 4B and remain single-agent
- `languages/java/detect-code-intelligence.sh`: jdtls-lsp availability and fallback messaging
- `languages/java/plan-large-batches.sh`: scoped Maven module planning, concise `RUN_DIR`, semantic-cost and module-sequential strategies, immutable file input
- `languages/java/collect-source-files.sh`: Java `src/main/java` manifest for full/scoped single-agent input
- `core/plan-file-batches.sh`: deterministic file-token batching with conservative review units, resolved project rules, and semantic-grouping affinity via `CC_CODE_REVIEWER_SEMANTIC_GROUPS_FILE` (group-aware FFD, fail-open)
- `core/relocate-findings.sh`: cross-file re-filing of findings whose evidence code uniquely matches another file in scope; in-file line-drift correction; 0-match/multi-match stay untouched
- `core/merge-batch-results.sh`: current-run batch status gate, wait/blocked/staged/full report generation, batch status summary, run-manifest coverage accounting, automatic pre-dedup relocation (fail-open), and partial-batch inclusion semantics (`partial_batches` / `partial_batch_ids` / `merged_batch_ids`); content-fingerprint cross-batch dedup (sha256 of file path ␀ dimension tag ␀ normalized evidence lines, line numbers excluded, legacy whole-block fallback only for blocks with neither a file line nor a closed fence) with the `dedup` stats object, resolved failure-class `[短标签]` error-column prefixes, and the steady-state `failed_by_class` summary object
- `core/show-batch-status.sh`: Markdown batch table, dynamic execution plans, cost-based time estimates, partial-batch runnable scheduling, and the optional 失败归因 attribution summary line
- `tests/core/test_core_filetype_rule_map.sh`: 文件类型专项清单 integrity guard — map↔disk consistency (no orphan docs; each doc's 适用 header must declare every pattern referencing it), first-match-wins, resolver e2e grouping with embedded content, java/frontend/python companion whitelist extension, zero-hit byte stability, and a cross-collector reachability cross-check that kills permanently unreachable mappings
- `tests/core/test_core_validate_resume_input.sh`: resume admission gate contract — single-line stdout (`GATE_OK=` / `INPUT_CHANGED=` / `RULES_CHANGED=` / `FROZEN_INPUT_MISSING=`), exit codes 0/1/2/3/4, fail-closed missing-artifact variants (frozen input outside RUN_DIR, plan lacking review_input_sha256, legacy rules snapshot under --rules), stderr `ERROR_*` + 建议 hint lines, and determinism
- `tests/core/test_core_merge_batch_results.sh`: fingerprint dedup keyspace isolation (`fp\0` vs `legacy\0`, evidence normalization shared with relocate-findings), `dedup` disclosure including N=0/M=0 omission rules, closed five-value failure_class resolution order (explicit → keyword fallback → unknown), and `failed_by_class` five-key zero-filled steady state omitted on zero failures
- `tests/core/test_core_plan_file_batches.sh` (+ `tests/test_phase11_plan_large_batches.sh`): both planners must persist `rules_snapshot_sha256` equal to the sha256 of review-rules.json bytes, and a real RUN_DIR produced by the planner must pass `validate-resume-input.sh <RUN_DIR> <PROJECT_DIR> --rules`; phase11 also freezes the security companion manifest in security mode with consistent `security_companion_manifest` declarations in plan.json and batch json
- `tests/core/test_core_mark_repeat_findings.sh`: incremental repeat-finding marker contract — same path + dimension tag + line-interval IoU > threshold appends `（上轮已报）`, 4-line stdout counters, zero-mark byte stability, idempotency, threshold/env precedence, and fail-open semantics
- `tests/core/test_core_compare_review_reports.sh`: cross-round compare contract — four buckets (new/persisting/resolved/not_reviewed) via fingerprint identity (priority drift and anchor point/range drift stay persisting; dimension drift does not), multiset min(N,M), reviewed-coverage gating from manifest / review-input.json / run-manifest.json (completed+reused incl. old_path), fail-open degradation, section idempotency, and usage/IO error exits
- `tests/core/test_core_export_sarif.sh`: SARIF v2.1.0 export contract — level mapping (P0→error / P1→warning / P2/P3/待确认→note), ruleId from dimension tags, partialFingerprints parity with merge dedup fingerprints, single-line `SARIF_EXPORTED=` stdout, usage/IO error exits, and single-agent `**位置**：` location lines (point / range / backtick-wrapped / multi-anchor / file-level forms)
- `tests/core/test_core_read_review_background.sh`: requirements/spec-file background reader contract — usage errors exit 1, fixed 7-line `BACKGROUND_*` stdout, relative path resolution (cwd then project dir), normalization (BOM / CRLF / trailing whitespace / blank-line collapse), code-point 8000-char truncation on a line boundary (8000 untouched, 8001 truncated), byte-stable reruns, fail-open statuses (`NOT_FOUND` / `NOT_REGULAR_FILE` incl. named pipes / `TOO_LARGE` / `EMPTY_CONTENT` / `READ_ERROR`), invalid UTF-8 degradation to U+FFFD, and write-failure exit 1
- `tests/security/test_security_upstream.sh`: upstream baseline integrity — manifest schema/paths/hashes, three-way sha reconciliation (manifest ↔ disk ↔ SHA256SUMS), NOTICE provenance markers, ASVS top-level Version=5.0.0, per-file Top10/API id self-evidence, pinned-commit cheat-sheet dir; verifies both runtime and full maintenance gates
- `tests/security/test_security_control_catalog.sh`: catalog contract — stable id regex/uniqueness, closed enums, first-batch 12 controls present, semantically reviewed ASVS/Top10/API mappings against local snapshots, profiles reference-only + bidirectional consistency, validator stdout contract and fail-closed tamper case
- `tests/security/test_resolve_security_controls.sh`: resolver contract — pure-browser React enables no node profile, express API → node-api, Vue+BFF → node-bff including server-only incremental input, MQ worker → node-worker, byte-stable reruns, fail-closed (invalid input/output dir/scope escape/tampered catalog/upstream)
- `tests/security/test_acceptance_regressions.sh`: cross-cutting acceptance cases for wrapped/renamed proxies, zero Node profile, quoted/URI secret masking, per-batch ledger gaps, missing outputs, and semantic elevation
- `tests/security/test_prepare_node_security_surface.sh`: surface contract — candidate kinds (routes/req.body/axios/child_process/fs/session), secure & vulnerable code both index without finding/severity fields, secret masking, selected=false and non-server extensions absent, byte-stable, line-cap limitation, no-node-profile refusal
- `tests/security/test_validate_security_report.sh`: report validator contract — compliant report passes; row missing/duplicated/out-of-scope/invalid status/reconciliation mismatch/confirmed-without-block/mapping drift/missing detectability/applicable-na/section-missing all fail closed
- `tests/security/test_security_resume_gate.sh`: planner freezes the six-tuple + frozen files; GATE_OK happy path; tampered controls/surface, catalog/upstream hash drift, path escape, legacy security run → exit 5; non-security plan with `--security` stays GATE_OK with explicit skip note
- `tests/security/test_offline_security_runtime.sh`: whole security chain (upstream check, catalog validate, resolve, surface, report validate, SARIF export) succeeds in a failing-network-stub environment with zero network attempts; static scan forbids runtime curl/wget/open-URL in scripts/core + scripts/languages
- `tests/security/test_update_owasp_baseline_contract.sh`: maintenance contract — usage errors, refuse-overwrite meta, UNVERIFIED license refusal, missing NOTICE refusal, verify-only pass/tamper/missing-dir, repo tree untouched (all offline)
- `tests/evals/node-security/`: 30 个脱敏最小 Node 夹具（11 条控制有专门评测夹具，含 SSRF 绕过与代理/身份专项正反对照；夹具不等于模型验证）+ `expected-controls.json` + 结构测试（不伪造模型召回率）
- `tests/test_phase15_business_background.sh`: business-background contract across the three review agents — parameter-table row, `### 业务背景使用规则`, incremental commit-message default source, and background-directed alertness
- `core/detect-fix-input.sh`: local Markdown path validation only; Feishu Doc/Base inputs are read through `lark-doc` / `lark-base`
- `core/detect-superpowers.sh`: optional Superpowers route capability detection
- `core/prepare-fix-workspace.sh`: current/branch/worktree strategies and dirty workspace protection
- Documentation contracts for interactive scan flow, report persistence, Feishu Base fields, fix-stage contracts, and test instructions

The plugin only supports macOS and Linux. Scripts are written in Bash and call `perl` (system-provided on macOS/Linux) for timeouts, JSON parsing, and text normalization—keep this mix when editing and verify through the local Bash suite.

### Testing Scripts Individually

```bash
# Test pre-scan scripts independently
bash scripts/core/detect-project.sh "/path/to/project"
bash scripts/core/detect-branches.sh "/path/to/project"
bash scripts/languages/java/project-scan.sh "/path/to/project"
bash scripts/core/detect-lark-plugin.sh
bash scripts/core/preview-recent-commits.sh "/path/to/project"
bash scripts/core/prepare-incremental.sh "/path/to/project" 5
bash scripts/core/detect-fix-input.sh "/path/to/report.md"
bash scripts/core/detect-superpowers.sh
bash scripts/core/prepare-fix-workspace.sh "/path/to/project" worktree "fix/review-findings"
bash scripts/core/collect-fix-metadata.sh "/path/to/project"
bash scripts/languages/java/detect-code-intelligence.sh "/path/to/project"
bash scripts/languages/java/plan-large-batches.sh "/path/to/project" standard main jdtls-lsp "全量代码" ai-planned
bash scripts/languages/java/plan-file-batches.sh "/path/to/project" standard main
bash scripts/core/show-batch-status.sh "/path/to/project"
```

### Node proxy and identity Security extension

Security + frontend agents must read `references/languages/frontend/node-proxy-auth-rules.md`, injected and checked by the Skill as `NODE_PROXY_AUTH_RULES_PATH` in both single and batch paths. Four controls are included in both node-api and node-bff (not pure browser or a node-worker-only profile; combined profiles use the union). Surface signals remain candidates only. Historical eval reports use their frozen catalog/expectations, not the current enlarged control set; never claim old model results validate the new controls. `tests/security/test_proxy_auth_controls.sh` tests applicable control retention, candidate navigation, determinism and report-row gates, not model recall.

### Modifying Review Logic

1. **Script logic**: Edit `scripts/*.sh` files directly
2. **Review flow**: Edit `skills/cc-code-reviewer/SKILL.md`
3. **Review dimensions**: Edit `references/languages/java/review-framework.md`
4. **Agent prompt**: Edit `agents/cc-code-reviewer.md`

**Critical**: Keep mode × dimension matrix consistent between `references/languages/java/review-framework.md` and `cc-code-reviewer.md`.

**Critical**: When changing scan flow or batch behavior, keep `README.md`, `AGENTS.md`, `CLAUDE.md`, `references/examples.md`, `skills/cc-code-reviewer/SKILL.md`, `agents/cc-code-reviewer.md`, and `tests/test_contract_docs.sh` synchronized.

### Modifying Fix Logic

1. **Fix flow**: Edit `skills/cc-code-fixer/SKILL.md`
2. **Input/workspace scripts**: Edit `core/detect-fix-input.sh` + `core/prepare-fix-workspace.sh` + `core/collect-fix-metadata.sh` together when the fix contract changes
3. **Fix report or Feishu contracts**: Edit `references/fix-report-format.md` and `references/fix-feishu-integration.md`

**Critical**: Keep fix statuses, report filename conventions, and Feishu field names consistent across skill, references, and tests.

### Plugin Installation

After making changes, reload the plugin:

```bash
/reload-plugins
```

Verify installation by triggering the skill with a Java review request such as `帮我审查这个项目 /path/to/project`.

### Tracking Upstream (OpenCodeReview)

When researching OpenCodeReview (`alibaba/open-code-review`) updates for absorption, do not query the GitHub API. Use the user's local clone at `/Users/jiangkun/Documents/github-project/open-code-review` (macOS workstation only — on the Linux workstation clone fresh from GitHub into a temp dir): run `git pull --ff-only` there first, then inspect new commits (`git log <last-absorbed-tag>..HEAD --oneline`) and release tags locally. Last absorbed baseline: v1.12.3 (implemented in v1.6.9); v1.12.7+3 / `cf64e70` (2026-09-21) had nothing absorbable. v1.12.8 → v1.14.4 / `d4f568f` (2026-11-25, 176 commits) evaluated 2026-11-26 and absorbed in v1.7.3: `--background-file` requirements-file background (as the 使用需求/规格文件 INTERACT option backed by `core/read-review-background.sh`: 1 MiB raw cap, 8000-char truncation, fail-open disclosure), delegate-mode inline behavior/impact analysis (as incremental 行为变更披露 with standalone entries, NOT the native-mode separate LLM analysis task), comparison-side code access (as 增量变更行定位与旧侧对照 with attribution markers and a safe `--no-ext-diff --no-textconv` command form), mispositioned-findings review-only wording (as file-level position degradation), and SQL review rules (as the 12th filetype checklist + Java companion `.sql` whitelist). Also fixed by that audit: our own mark-repeat/SARIF scripts only parsed `- 文件：` lines — single-agent `**位置**：` reports were silently invisible to repeat-marking and SARIF (now dual-format via the finding kernel). Not absorbed: native-mode `--analysis` task (extra LLM rounds), re-location LLM task, host plugins/CI-action/viewer items, non-core language expansions (Ruby/C#/Scala/Move/etc.).

## Important Notes

### Scan Interaction Contract

- Scan always runs the INTERACT flow after pre-scan.
- fast 模式只输出满足全部 P0 硬门槛的问题；INTERACT 选项必须直观标注“仅输出 P0”，最终执行计划必须再次显示“输出级别：仅 P0”。
- The flow confirms review mode and report handling before review entry; after entry, scope, and optional Maven stock strategy, it confirms the model before any batch decision, followed by optional batch execution count, optional concurrency, and final execution.
- After scope selection, the Skill must recalculate file/line counts from the current-scope manifest and call `core/decide-batch-mode.sh`. Reviews with `estimated_tokens <= 1000000` stay single-agent; Maven multi-module reviews in that range skip step 4B. Full reviews must say "all modules", never "selected modules".
- Module selection for large Maven projects must keep INTERACT payloads bounded: show module trees as normal text, keep fixed options small, and collect module paths through Other/free-form when needed.
- Incremental repeat suppression (v1.6.6): after the incremental `COMMIT_COUNT` confirmation, the Skill asks one optional single-select INTERACT (跳过（默认） / 对照历史报告（标记 + 对比） via Other path input) and stores `REPEAT_PREV_REPORT_PATH`; missing/unreadable paths degrade to skip (fail-open). When set, the main skill runs `core/mark-repeat-findings.sh "$REPORT_PATH" "$REPEAT_PREV_REPORT_PATH"` after the local report is persisted (batch path: after merge and `report_title` validation, before Feishu upload), shows the 4-line stdout counters, and appends `🔁 上轮已报标记：N 条（对照 {PREV_REPORT basename}，IoU>0.6）` to the final summary when `REPEAT_MARKED>0`; default IoU threshold 0.6 is tunable via `CC_CODE_REVIEWER_REPEAT_IOU_THRESHOLD`.
- Cross-round report compare (v1.6.8, absorbed from OpenCodeReview session compare): with `REPEAT_PREV_REPORT_PATH` set, the main skill runs `core/compare-review-reports.sh "$REPORT_PATH" "$REPEAT_PREV_REPORT_PATH" --reviewed-from <coverage>` after the repeat marking and before SARIF export. Findings are matched by content fingerprint (file ␀ dimension ␀ normalized evidence, line numbers excluded — same family as merge dedup; point/range anchors are both stripped so cross-round quoting drift never splits identity) into new / persisting / resolved / not_reviewed (multiset min(N,M) semantics; priority changes stay persisting). `--reviewed-from` supplies the current run's reviewed paths so prev-round findings outside scope count as not_reviewed instead of falsely resolved: single-agent passes `REVIEW_INPUT_PATH` (selected=true items), batch passes `$RUN_DIR/run-manifest.json` (coverage_sets.completed + reused, rename old_path included); missing/unreadable sources fail-open to three buckets. stdout is 8 lines (`COMPARE_*` counters), the report gains an idempotent `## 📊 与上轮报告对比` tail section, and `COMPARE_PREV_FINDINGS>0` appends `📊 与上轮对比：新增 X / 仍存在 Y / 已修复 Z / 未复审 W（对照 {PREV_REPORT basename}）` to the final summary.
- Churn-aware attention (v1.6.8, absorbed from OpenCodeReview churn stats): all three review agents read per-file `insertions`/`deletions` (+N/-M) from `REVIEW_INPUT_PATH` items and prioritize deep reads by churn; evidence quoting prefers changed lines over distant stable code.
- Secret-path protection & evidence masking (v1.6.9, absorbed from OpenCodeReview v1.12.3): `core/prepare-review-input.sh` force-excludes credential-looking paths (`.env` / `.env.*` with `.env.example`/`.env.sample`/`.env.template` exempt only when no unconditional secret rule also matches, `.ssh/**`, id_rsa/id_dsa/id_ecdsa/id_ed25519, `.netrc`/`_netrc`/`.npmrc`/`.pypirc`/`.dockercfg`, case-insensitive, path-only) as `exclude_reason=secret-path` at the highest precedence — manifest membership never re-includes them and rename old_path is checked too. All three review agents plus `references/report-format.md` and the security framework enforce 敏感值脱敏: evidence and advice never reproduce credential values verbatim; quote the key name and location with `***` masking and still emit the finding (e.g. 疑似硬编码密钥) — reports are uploaded to collaborative docs, so verbatim secrets are a second leak.
- Offline OWASP baseline & Node Security Control Catalog (frontend security, this release): `references/security/upstream/` holds immutable pinned snapshots (ASVS 5.0.0 JSON @ v5.0.0_release, Top 10:2025 en markdown, API Top 10:2023 en markdown, Node.js Security Cheat Sheet @ commit ef539da38a09; manifest + per-dir SHA256SUMS + NOTICE with CC-BY-SA-4.0 license verification), and `references/security/catalog/node-security-controls.json` is the single committed source of truth for 16 `CCR-NODE-*` controls (12 initial plus HOSTROUTE/PROXYCAP/JWTAUTH/PROXYTRUST) whose Top10/API/ASVS mappings are verified against the local snapshots (no placeholder IDs; catalog binds `upstream_manifest_sha256`). Review runtime is fully offline (`tests/security/test_offline_security_runtime.sh` enforces zero network attempts). In `security`+frontend runs the skill resolves applicable controls from the frozen input (`resolve-security-controls.sh` → controls/surface beside `REVIEW_INPUT_PATH`), enables `prepare-security-surface.sh` only when a Node profile is active (surface is navigation-only, never a finding list), injects `SECURITY_UPSTREAM_MANIFEST_PATH`/`SECURITY_CONTROL_CATALOG_PATH`/`SECURITY_CONTROLS_PATH`/`SECURITY_SURFACE_PATH`/`NODE_PROXY_AUTH_RULES_PATH` (literal 未启用/未生成 otherwise), and gates the report with `validate-security-report.sh` BEFORE repeat-marking/compare/SARIF/Feishu — a failing control ledger blocks SARIF export and Feishu upload while keeping the local report. Reports carry a 「🛡️ Security 控制覆盖」 ledger (closed five-status set, reconciliation `N = A + B + C + D`, `not_applicable` disclosed separately) and security finding blocks carry 安全规则 ID/标准映射/检测方式; SARIF uses stable `CCR-NODE-*` ruleId for blocks that declare one and falls back to dimension tags otherwise. Control coverage disclosure is NOT OWASP certification or ASVS compliance; `static_unsupported` is not a pass. Upstream upgrades go only through `scripts/maintenance/update-owasp-baseline.sh` (explicit maintainer flow; refuses UNVERIFIED licenses, writes nothing into the repo).
- Authorization-surface second pass: in `security` mode all three review agents must finish file coverage, then build an `entry × protected action` ledger and test horizontal object substitution, vertical function access, cross-tenant access, property authorization, batch/nested resources, and alternate execution paths. Ledger outcomes are the closed set `已绑定 / 未绑定 / 外部证据缺失 / 不适用`; reports disclose those counts because file coverage is not authorization coverage. The model eval pair `matrix-unbound` / `matrix-bound` exercises the four core authorization classes.
- Frontend & BFF security rules completion (v1.7.1, OWASP Top 10:2025 A05-aligned): `references/languages/frontend/node-rules.md` gains 「Node 服务端注入与危险 API 负面清单」 — prototype pollution (deep-merge of `req.body`, `__proto__`/`constructor` keys), command injection (`child_process.exec`/`execSync`/`spawn` with `shell: true` → `execFile`/array args), path traversal (`res.sendFile`/`fs` paths, `path.resolve` + root-prefix check because `path.join` does not neutralize `../`), SSTI, HTTP parameter pollution, NoSQL operator injection, unsafe deserialization — plus ReDoS and event-loop-blocking items. Frontend review-framework dim 6 adds CSRF (cookie-session BFF state-changing endpoints need SameSite or CSRF token; pure Bearer-header auth exempt only with evidence), tabnabbing (`rel="noopener noreferrer"`), mXSS/DOM clobbering (EOL Vue 2 template compiler CVE-2024-6783, stale DOMPurify), and a cross-reference to the node-rules checklist; the fast-mode P0 security definition now includes injection/RCE classes, and severity rules add 「注入与 RCE 直通定级」 (evidence-closed command injection / prototype pollution reaching template or child_process sinks / path traversal escaping the root must be P0). The security framework §3.3 cross-references the same checklist; node-rules stays unconditionally read by the frontend agent, so the new rules apply to all review modes. It also closes the remaining regular-mode OWASP Top 10:2025 gaps: dim 6 gains weak-crypto/unsafe-random (MD5/SHA-1/DES for passwords/signatures, `Math.random()` for security values, `rejectUnauthorized: false` — A04) and dim 9 gains security-event-audit-logging absence (login success/failure, 401/403 denials, sensitive export/admin ops without accountable logs — A09), both cross-listed in node-rules; frontend framework footer 2.6 → 2.7.
- Security rules expansion (v1.8.0, red-team exercise checkpoint alignment): enterprise Security framework (Security 1.2 → 1.3) gains six checkpoint directions — ① WebSocket/SSE long-connection entries (independent handshake auth, tokens never via URL query params, per-subscription/per-message authorization, stale subscriptions invalidated on reconnect, in-connection identity changes take effect); ② OIDC/OAuth2 federated login (state/nonce bound to session, strict redirect_uri allowlist, third-party identity binding/switching ownership decision against account takeover, implicit-flow token exposure, id_token signature + issuer/aud); ③ cache & search-replica authorization bypass (cache keys must carry user/tenant dimensions, sensitive responses need `Cache-Control: private/no-store`, search indexes/read models must reuse source-query authorization filters — a replica read that bypasses source authorization IS the leak path); ④ async export/import tasks (task/file ownership checks, temporary link expiry & revocation, OOXML XXE hardening, CSV/Excel formula-prefix escaping); ⑤ self-developed API signature & anti-replay (keyless concatenated signatures are NOT authorization evidence; timestamp window + nonce verified server-side per request; downstream must not blindly trust gateway-verified pass-through); ⑥ cross-environment config drift (dev/test/prod credential reuse, non-prod credentials reaching prod data). Tier-2 additions in the same pass: account-state↔session linkage (issued tokens must die on disable/lock/demotion/deletion, sensitive ops re-check current account state), object storage & presigned URLs (client-controllable signature params, over-long non-revocable expiry, direct upload bypassing server-side validation), RAG post-deletion visibility & entry-level permissions (deleted entries must leave the vector index, retrieval results filtered per entry), and rate-limit dimension coverage (account/IP/object/pagination/device/source — IP-only or account-only both fail). Language mappings in the same pass: Java framework 5.8 → 5.9 (§5.2/5.3/5.4/5.5/5.7/5.8), frontend framework 2.7 → 2.8 (dim 6 cache & subscription channels), node-rules +5 rules (WebSocket subscription auth / OIDC login / cache replica / async task & presign ownership / account-state linkage), Python framework 1.1 → 1.2 (dim 6, seven bullets), spring-config & django-core checklists each gain a multi-env config drift item; report format version synced 5.9. `test_contract_docs.sh` gains the v1.8.0 contract block (eight framework directions + three-language mappings + both checklist drift items + three footer assertions). A final audit pass closes four thin language mappings: Java gains TLS/certificate validation (trust-all TrustManager, constant-true HostnameVerifier), GraphQL field-level authorization (per-field authz, introspection off, query depth limits) and explicit business-state-machine jump wording; Python gains XXE (lxml/etree external entities, defusedxml).
- Business background injection (v1.6.6; requirements/spec file input added v1.7.3, upstream `--background-file`): the final confirmation step offers `确认执行（附业务背景）`; selecting it appends one single-select INTERACT (使用所审提交的 commit message（仅增量可选） / 使用需求/规格文件 / 跳过背景, custom text or a file path via Other). Choosing the file option without a path appends exactly one more conditional INTERACT for the path (改用所审提交的 commit message / 跳过背景, path via Other). The file is never read by eyeballing: the main skill runs `core/read-review-background.sh <path> <content-out> "$PROJECT_DIR"`, which resolves relative paths (cwd first, then `PROJECT_DIR`), reads regular files only (directories and named pipes are rejected before opening), caps the raw file at 1 MiB, normalizes content (BOM strip, newline and trailing-whitespace normalization), and truncates to 8000 code points on a line boundary with an inline notice; it always prints the 7-line `BACKGROUND_*` contract and exits 0 for every unusable-file status (`NOT_FOUND` / `NOT_REGULAR_FILE` / `TOO_LARGE` / `EMPTY_CONTENT` / `READ_ERROR`), so the skill fail-opens: fall back to the default background and disclose `业务背景文件未读取（…）`, never re-asking. `REVIEW_BACKGROUND` priority: file (`BACKGROUND_FILE_STATUS=OK`) > custom text > incremental commit-message text (the default when an incremental review gets no background) > `未提供` for stock reviews; non-file backgrounds keep the 8000-character cap with truncation disclosed, and successful file reads are disclosed as `业务背景来源：{basename}（需求/规格文件）`. All three review agents cite numbered acceptance criteria (e.g. PAY-1) from the background in related findings. Both the single-agent and batch prompt tables inject `| 业务背景（可选） | {REVIEW_BACKGROUND 或 未提供} |`.
- Incremental behavior-change disclosure (v1.7.3, delegate-mode inline behavior/impact analysis shape): in non-fast incremental reviews all three review agents run 行为变更评估 while reading each file — material behavior changes (removed/narrowed public interfaces or config, changed defaults, response/event contract changes, idempotency/retry semantics, permission or data-visibility changes) are reported even when intentional and defect-free, with affected workflow / before → after / supporting location. Intentional, defect-free changes are standalone `### 行为变更-N | …` entries under the report's 「🔄 行为变更披露」 section (omitted entirely when there is nothing to disclose); they are NOT P-level issues and are not counted in P0-P3/待确认 totals, while suspected defects stay as normally rated findings whose 意图判断 entry cross-references them. fast mode skips the assessment to honor its 仅输出 P0 contract. Incremental reviews are always single-agent, so merge scripts need no changes.
- Incremental changed-line and base-side access (v1.7.3, upstream comparison-side code access): agents must not re-derive the changed-file list, diff stats, or commit log with git, but they must look at the actual changed lines in order to attribute findings and establish before → after. `review-input.json` supplies the frozen `base_ref` / `head_ref`; agents run read-only per-file comparisons only for `selected=true` changed files, in a fixed safe form that disables external diff drivers and textconv filters (never executing repo-configured programs): `git --no-pager diff --no-ext-diff --no-textconv --no-color <base_ref>..<head_ref> -- "<path>"` for changed lines and `git --no-pager show <base_ref>:<path>` for the old side. Every incremental finding carries a fixed attribution phrase at the end of 问题 (待确认原因 for 待确认 items): 「（本次变更引入）」 when the evidence lines fall inside a changed hunk, 「（存量问题）」 otherwise or in expanded related files; attribution never changes severity, and pre-existing findings are still reported.
- File-level position degradation and dual-format location parsing (v1.7.3): when a finding's line number cannot be pinned (evidence not found in the claimed file and no unique relocation), all three review agents write the location as the bare file path with a 「行号未能钉准」 note instead of fabricating a line. Post-processing handles both location-line forms through the finding kernel: `first_location` returns the value and its kind (batch-list `- 文件：` = dash, single-agent report `**位置**：` = star) after deterministic cleanup (trim, backtick stripping, trailing 「同类」 aggregate-note stripping; free-text parentheticals are never stripped), and `parse_location_anchor` keeps the strict whole-form contract for dash lines (legacy behavior, byte-identical for merge dedup / relocate / SARIF) while parsing star lines leniently — leading `path:N(-M)` anchor → leftmost anchor anywhere → leading path-like token (config/method-level locations); pure prose such as a bare call chain yields no anchor instead of a garbage path. mark-repeat/SARIF/compare all use it; SARIF also accepts `**建议**：` advice lines so single-agent results keep their fix suggestion in `message.text`. File-level entries participate in dedup/compare/SARIF (uri only) but not in repeat-marking line-interval IoU (no anchor = not comparable).
- SARIF export (v1.6.6): the multi-select report-handling step gains `SARIF 文件（本地 .sarif，CI 对接）`; when selected the main skill runs `bash "${PLUGIN_ROOT}/scripts/core/export-sarif.sh" "$REPORT_PATH" "${REPORT_PATH%.md}.sarif" --project-name "$PROJECT_NAME"` after the local Markdown report is persisted (batch path: after the merged report is generated) and shows the `SARIF_EXPORTED=` line. SARIF is local-only, never affects or gates Feishu uploads.
- Do not preserve command-line compatibility that bypasses interaction.

### Batch Planning Contract

- Maven multi-module stock batching uses `languages/java/plan-large-batches.sh` only after the current review scope satisfies `estimated_tokens > 1000000` and step 4B selects a batching strategy. At or below 1M estimated tokens, Maven multi-module repositories remain single-agent.
- `languages/java/plan-large-batches.sh` receives `PROJECT_DIR`, `REVIEW_MODE`, branch, `SEMANTIC_LEVEL`, `REVIEW_SCOPE`, and `STOCK_REVIEW_STRATEGY`. Its batch budget is fixed for 1M context (`CONTEXT_WINDOW_TOKENS=1000000`, `CONTEXT_SCALE=5`).
- All supported models use fixed 1M-context batching. The shared file planner defaults to a 500000-token input budget and uses deterministic First-Fit Decreasing packing; `CC_CODE_REVIEWER_BATCH_TOKEN_BUDGET` remains available for explicit file-batch tuning.
- `STOCK_REVIEW_STRATEGY` defaults to `single-agent`; after the current scope reaches the Maven large-repo gate, step 4B may set `module-sequential` for one batch per current-scope module or `ai-planned` for semantic-cost planning.
- Maven large-repo dependency-graph affinity (v1.6.0): `plan-large-batches.sh` uses the already-collected `module_dependency_edges` during packing — modules connected by a dependency edge get a 15% cost-tolerance relaxation (equivalent to ~×0.87 discount) so related modules pack into the same batch; neither the LOC hard limit nor `HARD_MAX_BATCH_COST=325000` may be exceeded. `plan.json` declares `affinity_enabled: true`; `batch.json` `affinity_edges` outputs the in-batch hit edges (same source/value as `module_dependency_edges`) for agent reference. Every batch route must also retain `review-input.json`; `run-manifest.json` coverage paths are repository-relative and stable `item_id` values must remain identical across clone/workspace roots.
- Maven multi-module stock batching must never fall back to `languages/java/plan-file-batches.sh`; that planner is only for Maven single-module, Gradle, or unknown Java projects.
- Pre-scan, batch-planning, and batch-agent formal scan Java file/line counts must include only `src/main/java` production sources; `src/test/java` test sources must not contribute to review scale, file batch manifests, or formal batch findings.
- Security 大仓库伴随文件清单：`languages/java/plan-large-batches.sh` 在 `REVIEW_MODE=security` 时额外冻结 `RUN_DIR/security-companion-manifest.txt`（构建描述符、`src/main/resources` 定向配置与 CI/容器白名单，即 collect-source-files 伴随层，与 `src/main/java` 主清单互斥）；`plan.json` 与每个批次 json 声明 `security_companion_manifest`（非 security 模式为 null）。批次 agent 将清单内文件作为 Security 证据范围：不计入 Java 覆盖率与行数统计，但允许作为正式安全问题位置，是 `scan_roots` 边界的唯一例外。
- Selected module paths must be relative paths inside `PROJECT_DIR`; absolute paths, `..` path traversal, and resolved paths outside the project root must be rejected before planning.
- Frontend selected-directory reviews must filter the immutable source manifest through `languages/frontend/filter-source-manifest.sh`; `src/components` or `components` matches every supported package-local `*/src/components/` in React/Vue/Node monorepos, while full paths such as `apps/web/src/components` match only that package; BFF server-layer directories (first-level dirs of `SERVER_ROOT:formal` package roots, e.g. `controllers`) match by package-root prefix.
- Frontend formal scope (v1.7.0) includes a signal-gated BFF server-root layer: server-side `.js/.mjs/.cjs` at the package root and first-level non-noise dirs of supported packages (legacy BFF scaffolds keep server code outside `src/`); qualification = `package.json` `main`/`scripts.{start,dev}` entry resolving to a real JS outside `src/`, or a strong server signal file (express/koa/fastify require, `.listen(`, `createServer`, router verbs, `RequestMapping` variants); collection = root files minus build/test config basenames plus weak-module-signal files in first-level dirs; `.ts` never enters the server layer; capped by `CC_CODE_REVIEWER_SERVER_ROOT_LIMIT` (default 200, 0 disables), disclosed as `SERVER_ROOTS_ADDED=N` on stderr.
- `RUN_DIR` names are fixed as `{YYYYMMDD-HHMMSS}-{branch_slug}-{REVIEW_MODE}`. Scope, strategy, task type, selected modules, and totals must be read from `plan.json`, not inferred from the directory name.
- Merged batch reports are complete only when all planned batches are included in the merge. Completed but non-target batches remain leftovers, keep the report `[阶段性]`, and must not inflate the merged finding count.
- partial 批次状态语义 (v1.6.4): the batch status enum is pending/running/completed/failed/partial. A batch agent interrupted with at least one formal finding must write the partial finding list to `BATCH_RESULT_PATH` plus `"status":"partial"`, `finding_count`, and an interruption `error`; zero output stays `failed`. `partial` batches remain runnable and are re-run as a whole batch; merge includes their produced findings (labeled `部分完成已纳入`) but conservatively does NOT count their coverage, and the merged report stays `[阶段性]` with `summary.json` exposing `partial_batches` / `partial_batch_ids` / `merged_batch_ids`. A target `partial` batch without a result file or formal finding is treated as blocked.
- Merge-stage cross-file re-filing (v1.6.4): `core/merge-batch-results.sh` automatically runs `core/relocate-findings.sh` on every included batch result before dedup (fail-open — relocation failure never blocks the merge). It corrects in-file line drift first, then re-files a finding to another file only when its quoted evidence code matches exactly one file in the review scope; `summary.json` gains a `relocation` object and the report's 覆盖说明 gains 跨文件重归档 lines.
- Semantic-grouping affinity for the file-token planner (v1.6.4): `core/plan-file-batches.sh` accepts env `CC_CODE_REVIEWER_SEMANTIC_GROUPS_FILE` (TSV `<group_key>\t<file_path>`, repository-relative or absolute, fail-open on missing/unreadable/zero-match) and packs grouped review units together with group-aware FFD; hard budget limits always win over affinity. `plan.json` discloses `semantic_grouping_enabled` / `semantic_groups_path`, and batch json gains `semantic_group_ids` only when enabled. The main skill invokes `core/prepare-semantic-groups.sh` for incremental review-input metadata and writes the single-agent sidecar before injection.
- Batch agent result template (v1.6.4) must end with a `## 覆盖情况` section (已审文件 N/M plus per-file skip reasons), enforcing per-file coverage duty for minor files inside each batch; partial interruption must still disclose incomplete coverage honestly.
- `core/merge-batch-results.sh` must deterministically deduplicate identical finding blocks across included batch results before writing `summary.json.finding_count`.
- `summary.json` from `core/merge-batch-results.sh` must include `report_title`; the merged Markdown report's first non-empty line must be `# {report_title}` before any Feishu cloud-doc upload.
- Batch status must be shown as normal assistant-visible Markdown, not only as collapsed shell output. The table header is `| 批次 | 状态 | 行数 | 文件数 | 模块 |`.
- Batch execution options and concurrency options are dynamic. Do not show impossible options such as 5 batches when only 3 are runnable, and never offer concurrency greater than `RUN_BATCH_COUNT`.
- 文件类型定向规则清单 (1.6.5): `resolve-review-rules.sh` 依据 `scripts/core/filetype-rule-map.json` 的有序 pattern（first-match-wins、大小写不敏感）向 review-rules.json 叠加输出 `filetype_checklists` 组（pattern / checklist / doc / files / content 内嵌；无命中时整键缺省），映射到 `references/review-checklists/*.md` 共 12 份清单。三个 collector 增加伴随文件白名单层：Java 为模块构建描述符 + `src/main/resources` 定向模式 + CI/容器文件（硬上限 200，stderr `COMPANION_FILES_ADDED=N` 披露）+ v1.7.3 起 `.sql`（限 `src/main/resources`、`db/`、`sql/` 目录，排除 `src/test` 与剪枝目录）；前端并入各 package 根 package.json；Python 并入根 requirements*/pyproject.toml。三个审查 agent 阶段 C 对命中的正式发现叠加执行清单检查：ignore 冲突以 ignore 为准、无命中不引用清单。
- Merge 跨批次指纹去重口径 (1.6.5): `dedupe_issue_blocks` 的身份键 = sha256(文件路径 ␀ 维度标签 ␀ 归一化证据行)——证据行归一与 relocate-findings.sh 同口径（trim → 剥 +/- → trim、空行全弃），路径按原字节保留（不做相对化/小写化），行号与措辞不入键；legacy 整块折叠键仅兜底「无 `- 文件：` 行且无闭合围栏」的块，键空间 `fp\0` 与 `legacy\0` 隔离绝不互相命中。`summary.json` 在 finding_count 后新增 `"dedup": {"input_findings": N, "merged_duplicates": M, "output_findings": K}`（N=0 时整对象省略）；覆盖说明区在 M>0 时追加披露行「跨批次去重：N 条发现中合并重复 M 条（按文件 × 维度 × 证据代码指纹），保留 K 条。」
- failure_class 失败归因 (1.6.5): 状态 JSON 的 failed/partial 必填封闭五值枚举 context_exhausted / tool_budget_exhausted / output_truncated / cancelled / unknown（completed 禁带）。merge 解析次序：显式值恒优先（枚举外视为未填写）→ 缺失走确定性中文关键词回退（上下文|context→context_exhausted；工具|轮次|tool→tool_budget_exhausted；中断|截断|truncat→output_truncated；取消|cancel|interrupt|ctrl→cancelled；其余 unknown）→ 兜底 unknown。`summary.json` 在 failed_batches 组后新增 `"failed_by_class"` 五键含零对象（零失败时整体省略；计数和恒等于 failed_batches）；run-manifest 的 failed/partial 条目写入解析后枚举（字面量 "partial" 绝迹）；错误列展示为 `[短标签] 原error`（上下文耗尽/工具预算耗尽/输出中断/已取消/未知）。show-batch-status footer 输出归因行与三类重试提示（工具预算耗尽/输出中断可原样重试；上下文耗尽建议拆批缩小范围；已取消先人工确认）——归因展示只采信显式声明、不做文本猜测，这是有意保留的行为。
- Security 冻结快照与门禁 (frontend file-batching): `core/plan-file-batches.sh` 在 `language_id=frontend` 且 `review_mode=security` 时把 `RUN_DIR/security-controls.json` 与（Node profile 启用时）`RUN_DIR/security-surface.json` 一并冻结，`plan.json` 记录 `security_controls_path/sha256`、`security_surface_path/sha256`（无 Node profile 为 null）、`security_catalog_path/sha256`、`security_upstream_manifest_sha256` 六元组；每个 batch agent 注入同一份冻结产物（surface 命中但代码位于其他批次时只记「跨批依赖待复核」）。合并时 `core/merge-batch-results.sh` 按 control ID 聚合各批控制台账（优先级 finding_confirmed > external_evidence_missing > static_unsupported > checked_no_finding；遗留批次存在时 checked_no_finding 追加「部分批次未完成」披露；冻结适用控制无任何已纳入批次报告时聚合为 external_evidence_missing），`summary.json` 暴露 `security_control_coverage`。恢复门禁新增 `--security` 旗标与 exit 5 `SECURITY_SNAPSHOT_CHANGED`：controls/surface 缺失、越出 RUN_DIR 或哈希不符、catalog/upstream 基线漂移、legacy security run 缺字段一律 fail-closed；非 frontend+security 计划即使传 `--security` 也明确跳过保持 GATE_OK；原 exit 0-4 契约不变。
- 续跑准入门禁 (1.6.5): 两个 planner（`core/plan-file-batches.sh` / `languages/java/plan-large-batches.sh`）写 plan.json 时记录 `rules_snapshot_sha256`（review-rules.json 字节哈希；shasum -a 256 → sha256sum → perl Digest::SHA 回退链）。恢复旧 RUN_DIR 必须先执行 `scripts/core/validate-resume-input.sh <RUN_DIR> <PROJECT_DIR> --rules`：exit 0 输出单行 `GATE_OK=<run_id>` 才放行进入既有调度流程；exit 2 INPUT_CHANGED（快照哈希不符、冻结输入缺失、review_input_path 越出 RUN_DIR、plan 缺 review_input_sha256 一律 fail-closed）、exit 3 RULES_CHANGED（仅 --rules 校验；legacy 缺字段 = 固定串 'legacy run lacks rules snapshot' 且同样 fail-closed）、exit 4 FROZEN_INPUT_MISSING、exit 1 用法错误（stderr 两行含机器可 grep 的 `ERROR_<REASON>` 行与中文建议行）。任何非零结果都禁止列出可调度批次——弃用旧 RUN_DIR，由用户确认后整体重新规划并新建 RUN_DIR。

### Fix Mode Detection

- **Fixed interactive mode**: `cc-code-fixer` always requires interactive confirmation. No command-line bypass parameters.
- User provides project path only; all fix planning is collected through INTERACT steps.

### INTERACT Usage

Each interaction step must:
- Call INTERACT exactly once
- Treat `multiSelect` as logical configuration; translate it to the current adapter's tool schema. Claude Code uses `multiSelect: false`, except steps that allow selecting multiple values.
- Present clear options with descriptions
- Wait for user response before proceeding

**Never**: Merge multiple steps into one message, or use plain text questions.

Codex must follow `runtime/codex.md`: prefer the available asynchronous native option tool, otherwise use the synchronous tool only when its mode and purpose restrictions permit. Codex 禁止文本降级; explain and block the affected step if no allowed native tool is available. Tool return and preselected options are not user confirmation; wait for the actual answer before advancing. Multi-select choices must preserve every allowed combination through consecutive single-select questions when necessary.

### Parameter Injection

Sub agent receives parameters via prompt injection, including:
- Project path, type, scope, mode
- Immutable `REVIEW_INPUT_PATH` and `REVIEW_RULES_RESOLVED_PATH` for every single-agent route; Java must not rediscover the formal range with Glob
- Pre-scan results (project structure, modules)
- Incremental data (git log, changed files, diff stats)
- File batch parameters when `strategy=file-token-batching`: `BATCH_FILE_LIST_DIR`, per-batch file list, batch index, output mode
- Maven large-repo batch parameters: `RUN_DIR`, `BATCH_PLAN_PATH`, `BATCH_STATUS_PATH`, `BATCH_RESULT_PATH`, `scan_roots`, and `SEMANTIC_LEVEL`; formal findings must stay inside `scan_roots`, while jdtls must be used for semantic lookup when `SEMANTIC_LEVEL=jdtls-lsp`

**Sub agent must**: Use these parameters directly, never re-ask user.

### Feishu Integration

Uses `lark-cli` command with:
- `lark-doc` skill for cloud documents
- `lark-base` skill for bitable (multi-dimensional tables)

Before creating a Feishu cloud document, validate that the Markdown file starts with a level-1 title. Never upload titleless content that would appear as `untitled`.

**Never** use deprecated tools like `feishu_create_doc` or `feishu_bitable_*`.

### Report Format

Report format is defined in `references/report-format.md` — follow it exactly when modifying output structure.

Fix report format is defined in `references/fix-report-format.md`. Feishu fix-stage read/write behavior is defined in `references/fix-feishu-integration.md`.
