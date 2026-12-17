# Changelog

Notable changes to se-harness-copilot. Versions follow Semantic Versioning.

## [1.5.0] - 2026-12-16

### Added
- Human-only approval records for requirements and AI-eval changes, plus hook enforcement.
- Resumable goal-run state, phase tracking, and REQ-scoped gate guidance.
- A shared structural-memory interface and synchronized convention fragments for agents.
- Shell lint recommendations with ShellCheck installation and a syntax-only fallback.
- Project AI-eval workflows, including `/harness-eval`, `/harness-eval-improve`, approval guards,
  budgeted runs, and optional adapters.
- Reviewer-led design review for medium and large goals, with findings included in PR evidence.
- Bundled templates and registries in the Copilot plugin for project vendoring.

### Changed
- Bootstrap, scan, sync, goal, conventions, and update workflows now cover evals, shell lint,
  approvals, and bundled plugin assets.
- Copilot hook input parsing handles both supported payload shapes.

### Fixed
- `inject-context.sh` reads requirement status from frontmatter only.
- Migration parsing uses portable `awk`; agent export preserves the `.agent` suffix.
- Evidence scanning reports shell scripts and AI/LLM dependencies.
