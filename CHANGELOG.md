# Changelog

Notable changes to se-harness-copilot. Versions follow Semantic Versioning.

## [1.6.0] - 2026-12-19

In step with upstream se-harness v1.6.0: fixes from its first full trial install on a two-app
mono-repo, adapted to Copilot.

### Added
- `scripts/se-harness.sh`, a stable approval launcher vendored into `tools/harness/`:
  `bash tools/harness/se-harness.sh approve-requirement REQ-NNN`. It runs the vendored script beside
  it, else the newest installed se-harness-copilot plugin. Gate and guard messages point to it.
- `scripts/install-graphify-git-hook.sh`: adds (or `--uninstall`s) a marked block in the repo's git
  `post-commit` hook, so every commit, the user's own included, refreshes Graphify's graph. It
  respects `core.hooksPath` and worktrees, keeps an existing hook, and leaves a non-shell hook alone.
- `--unit <name>` on `/harness-scan`, `/harness-conventions` and `/harness-bootstrap`, matched exactly.
- A REQ's `## Contract changes` section: the approval covers it, and `contract-check.sh` lets
  exactly those contracts through. Undeclared changes, or a list edited after approval, still block.
- `cloud: oci` and `cloud: cloudflare` as allowed values.
- `doc-extract.sh --images` for pictures in `.docx` files, scanned PDFs and images.

### Changed
- Question design in init, bootstrap, scan and conventions: at most four options, no "None" in a
  multi-select. Bootstrap's install choice is "recommended set / group by group / skip".
- `/harness-goal`: a tracker-and-branch preflight (0c), an offer to close a finished run that is still
  open, Jira status moves, a test-issue-type check, and commits of the approval record and of the
  tier-2 memory log before the PR and at close.
- `/harness-mem-graphify` keeps a managed `.graphifyignore` block (app-only graphs), runs Graphify with
  `GRAPHIFY_BACKEND=none` unless `memory.graphify.llm_labels: true`, and wires the update hook as a git
  `post-commit` hook. The Copilot `postToolUse` hook is only a fallback, and it stands down when the
  git hook is installed. `graphify-update-hook.sh` also works from a mono-repo root.
- `/harness-bootstrap` checks for port clashes before offering a `localhost` host, keeps managed
  `.prettierignore` and `.gitattributes` blocks for harness files, checks the environment credentials a
  plugin's MCP server needs, and adds no eval judge, adapter, CI job or secret before the first AI feature.
- `/harness-mem-wiki` checks that the MCP tools are loaded, trims `ATLASSIAN_BASE_URL` to the site URL,
  looks at pictures, and corrects misheard domain terms in transcripts.
- The AGENTS.md template asks agents to offer `/harness-goal` for non-trivial work, never stash or
  switch branches unasked, and run apps against a scratch copy of local data.

### Fixed
- The init structural-memory question dropped Sourcegraph (five choices, four slots).
- Workspace setup now creates the workspace-root `.env.harness`, `.harness/requirements/` and
  `.harness/approvals/`.
- The approval guard no longer blocks read-only commands such as `ls .harness/approvals 2>/dev/null`.
- harness-check no longer reports "hooks not enabled" in a mono-repo unit: it looks for Copilot hooks
  or a vendored `gate-check.sh` in parent directories up to the repo root, and for an installed
  se-harness-copilot plugin.
- `graphify-update-hook.sh` reads `structural_driver` exactly, skips rebase replays, runs once at a time
  per unit, and no longer misses a repo's first commit.

## [1.5.1] - 2026-12-18

Upstream se-harness v1.5.1 added the EGM (Elephant-Goldfish Model) methodology. EGM doesn't support
GitHub Copilot CLI, so it is **not available** in this edition: there is no
`/harness-methodology-egm`, and init and bootstrap never offer it. The registry lists `egm` as
`unsupported`. `workspace-validate.sh` still accepts `methodology: egm`, so a manifest shared with
Claude Code users stays valid; `/harness-goal` says EGM isn't available and runs the built-in loop.
The approval fingerprint covers a REQ's `egm_design` file, the same as upstream, so such REQs still
gate correctly.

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
