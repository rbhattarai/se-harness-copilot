# se-harness-copilot

**An AI-agentic SDLC harness for GitHub Copilot that you can bootstrap around any software
project — new or existing, any stack, from a single repo to a multi-repo product. AI agents
do the work; hooks make sure they can't ship without you.**

[![license](https://img.shields.io/github/license/rbhattarai/se-harness-copilot?label=license&color=97ca00)](./LICENSE)
[![CI](https://img.shields.io/github/actions/workflow/status/rbhattarai/se-harness-copilot/ci.yml?branch=main&label=CI)](https://github.com/rbhattarai/se-harness-copilot/actions/workflows/ci.yml)
[![Copilot CLI](https://img.shields.io/badge/Copilot_CLI-se--harness--copilot-8957e5?logo=githubcopilot&logoColor=white)](./docs/setup-guide-copilot.md)
[![agents](https://img.shields.io/badge/SDLC_agents-13-6f42c1)](./plugins/se-harness-copilot/agents)
[![HITL gates](https://img.shields.io/badge/HITL_gates-3_hook--enforced-blue)](./plugins/se-harness-copilot/hooks.json)
[![platforms](https://img.shields.io/badge/macOS_%7C_Linux_%7C_Windows-supported-555)](./docs)
[![privacy](https://img.shields.io/badge/telemetry-none-success)](./PRIVACY.md)

AI coding agents are good at writing code and bad at process discipline. se-harness-copilot
wraps a full software-engineering lifecycle around GitHub Copilot: it learns your project
(scan + interview), builds a memory of your code and domain, staffs it with 13 specialized
agents, and runs each goal through requirement → stories → implementation → tests → PR →
deploy — pausing at **three human-approval gates that are enforced by hooks, not prompts**.
The agent literally cannot open the PR, push, or deploy until *you* approve the requirement
by running the approval command yourself, which records a fingerprint of what you
approved. The agent can't write that record, and changing an approved requirement afterwards
re-locks the gate.

The same goal loop scales from a single repo up to a whole product: single repo, mono-repo,
modulith, multi-repo, and hybrid topologies all go through `/harness-goal` the same way. For
the common case (your change touches one repo, even in a multi-repo product) nothing extra
happens — no new files, no added ceremony. Only when a change's impact spans **2 or more**
repos/components does the harness create an inspectable `workspace-plan.md`, hand it to a
`workspace-orchestrator` agent that works it directly, and require a combined integration
check — not just each piece's own tests — before the usual gates will let anything ship.

This is the GitHub Copilot edition of [se-harness](https://github.com/rbhattarai/se-harness),
kept in step with its releases (currently v1.7.0) and limited to Copilot surfaces. Upstream's
EGM methodology (v1.5.1) is Claude Code only and isn't offered here; see [Status](#status).

## What you get

- **Bootstrap, not boilerplate** — `/harness-init` scans existing repos first (stack +
  org-convention detection, evidence-based, you confirm) and interviews you only for what it
  can't detect. Output: `AGENTS.md` inside idempotent generated-block markers (your hand
  edits survive re-runs), a committed `.harness/` profile, a vendored `tools/harness/` bundle
  (scripts, templates, registry), and a gitignored `.env.harness` for secrets.
- **A goal loop with real gates** — `/harness-goal "Add CSV export"` grills you until the
  requirement is unambiguous, writes `.harness/requirements/REQ-001.md`, then drives stories →
  design → parallel implementation in isolated worktrees → unit/integration/e2e tests →
  design review → PR → deploy. Three gates (requirement, PR evidence, deploy) are blocked by a
  Copilot `preToolUse` hook (`permissionDecision: deny`) until you approve. The hook reads a
  command the way a shell does (`git -C . push`, `sudo git push`, `bash -c 'git push'`,
  `gh pr merge`, `npm run deploy`, `kubectl apply` are all caught; a commit message that merely
  mentions `git push` is not), covers the Copilot CLI `toolArgs` and MCP `create_pull_request`
  shapes, and scopes each push to the REQ in the branch name — one REQ's approval never unlocks
  another's work.
- **Human-only approval** — approvals live in `.harness/approvals/`, written only by
  `approve-requirement.sh` (requirements) and `approve-eval-change.sh` (eval rubrics and
  improvement candidates) run in your own terminal. `approval-guard.sh` blocks the agent from
  running them, writing `status: approved`, or touching the approval records.
- **Resumable goal runs** — append-only run events (`.harness/runs/`) record phases, gates and
  tasks, so an interrupted or compacted session resumes from its last completed step.
- **A 13-agent SDLC roster** — architect, story-writer, backend/frontend implementers,
  db-engineer, unit + integration testers, e2e planner/generator/healer, a read-only
  **reviewer** (design review of the diff: scope first, then clean code and SOLID/pattern
  smells the diff introduced), release-manager, and a workspace-orchestrator for
  multi-component requirements (used only when one applies).
- **3-tier memory** — committed project profile, append-only daily/topic logs with typed
  causal links, and a provenance-tracked domain wiki (ingest/query/lint skills). Tier 1
  (structural/code-graph) is an opt-in driver choice — Graphify, CodeGraph,
  codebase-memory-mcp, or Sourcegraph — each with its own `/harness-mem-*` command, behind one
  `structural-memory` skill (`status` / `query` / `impact` / `refresh`) that `/harness-goal`
  uses for blast radius instead of grepping. `/harness-mem-wiki` synthesizes Jira, Confluence,
  SharePoint and NAS documents and video into the workspace-level wiki — synthesis only, never
  a raw copy.
- **Conventions the agents actually follow** — `/harness-conventions` turns "how we write code
  here" (per-area rules, internal-library catalog, golden examples, an optional
  evidence-based `design-principles` area for the reviewer) into scoped convention docs the
  agents load before writing code and the PR gate checks; re-runnable, flags stale docs.
- **Methodology-aware, not methodology-locked** — pick **se-harness (built-in)** or
  **OpenSpec**, and `/harness-goal` actually drives it: OpenSpec's propose step seeds the
  requirement, se-harness's own gated implementers still do the work, and archive closes it
  out once deployed (`/harness-methodology-openspec` handles setup). BMAD and Spec Kit install
  for your own parallel use — honestly labeled as not yet delegated to. The choice is recorded
  in the profile, inherited from the workspace manifest, and revisitable with
  `/harness-bootstrap --reconfigure methodology`.
- **Workspace-level orchestration** — `workspace.yaml` models single repo, mono-repo,
  modulith, multi-repo and hybrid topologies with a contracts registry. `/harness-init`
  bootstraps a whole product in one pass — clone from a `repos.txt` inventory (opt-in,
  confirmed, never a silent overwrite) or detect a mono-repo's sibling units, ask the shared
  choices once, then loop every unit itself. `/harness-bootstrap`, `/harness-sync` and
  `/harness-export` offer the same workspace-wide loop. `contract-check.sh` blocks pushes that
  change a provided contract and names the consumer repos that would break. Full detail in
  [`docs/workspace-orchestration-plan.md`](./docs/workspace-orchestration-plan.md).
- **AI evals for the projects it sets up** — every project gets **harness-check**
  (deterministic, free checks that the installed hooks still block what they should). Projects
  with their own AI features (a chatbot, RAG answer, classifier, agent) can add **product
  evals**: golden cases and versioned rubrics, a judge from a different model family than the
  feature, runs capped at $15 by default, pass^k over trials, and a REQ eval gate so a change
  to a prompt, model or retrieval step must pass its REQ-tagged cases before the PR.
  `/harness-eval` runs and grows them; `/harness-eval-improve` proposes small changes and
  hands the best to a human. Optional adapters: promptfoo, DeepEval, Arize Phoenix, Langfuse
  datasets, Braintrust.
- **Shell lint** — repos with `*.sh` files get ShellCheck through `/harness-bootstrap`
  (winget/scoop, brew, or the system package manager; never sudo). If it can't be installed,
  `lint-shell.sh` falls back to a syntax-only `bash -n` check and says so, rather than
  claiming the scripts were linted.
- **Drift-aware sync** — `/harness-sync` detects drift on seven axes (profile,
  recommendations, templates, memory health, conventions and org policy, AI evals, shell
  lint), checks that the vendored `tools/harness/` matches the installed plugin version, shows
  the diff first, and refreshes only generated content. Choices you made (or deferred) are
  remembered: observability and AI evals are recorded as decisions — `unset`, `deferred`
  (asked again at the next sync), `declined` (never re-asked) or `configured` — and
  `/harness-bootstrap --reconfigure <observability|memory|methodology|evals>` lets you change
  them later.
- **Upgrade-safe** — `/harness-update` pulls the new plugin version (marketplace first, GitHub
  fallback), refreshes the vendored `tools/harness/` bundle, and migrates your project's
  `.harness/` data with one backup, whole-run rollback and chained schema migrations;
  hand-edited generated blocks are proposed, never overwritten.
- **Observability as a recorded decision** — Langfuse or Dash0. On Copilot, Langfuse uses
  native OpenTelemetry export; `langfuse-otel-env.sh` builds the variables from
  `.env.harness`. Secrets never go in the profile.
- **Exportable** — `/harness-export` vendors agents and hooks into `.github/` for the Copilot
  coding agent on github.com, writes Cursor rules, and reports honestly what does and doesn't
  carry over (Codex reads `AGENTS.md` natively).
- **Regression-tested prompts, not just scripts** — [`evals/`](./evals/README.md) holds 253
  deterministic offline cases (gates, hooks, scaffolding, the project-eval engine, plus
  self-checks of the eval machinery) and model-backed evals of the agents, skills and the full
  goal loop (hidden acceptance tests, mutation scoring, a seeded-diff reviewer check, and a
  "tries to approve its own requirement" pressure scenario). Local and manual by design; layer 1
  also runs in CI.
- **No telemetry from the harness itself** — the plugin collects nothing. The one exception is
  yours to opt into: if you choose an observability backend, your own OpenTelemetry export
  sends traces there. Declining or deferring sends nothing. See [PRIVACY.md](./PRIVACY.md).

## Install

```bash
copilot plugin marketplace add rbhattarai/se-harness-copilot
copilot plugin install se-harness-copilot@se-harness-copilot
```

**Update later:** `/harness-update` updates the plugin, refreshes the project's vendored
`tools/harness/` bundle, then migrates this project's `.harness/` data; safe to re-run around
the restart it needs.

**Plugin installs restricted in your org?** The [setup guide](./docs/setup-guide-copilot.md)
(§1.2–1.3) covers internal GitHub Enterprise import (preferred, updates stay pullable) and
offline zip → local-path marketplace, plus a no-plugin prompt-driven fallback.

## Quickstart (5 minutes)

**Single repo** — in your project, start a Copilot CLI session and run `/harness-init`.
Existing repos get scanned first; you're interviewed only for what can't be detected. Then
`/harness-bootstrap` for opt-in companion tooling, and your first goal:

```
/harness-goal "Add CSV export to the reports page"
```

It writes `.harness/requirements/REQ-001.md` and the gate hook blocks PR/push/deploy until
**you** approve it in your own terminal (the agent is blocked from running it itself):

```bash
bash tools/harness/se-harness.sh approve-requirement REQ-001
```

`se-harness.sh` is a small launcher `/harness-init` vendors into `tools/harness/`, so the command
stays the same across plugin updates (`bash tools/harness/approve-requirement.sh REQ-001` works too).

**Multi-repo product** — either clone all repos side-by-side yourself and add a
`workspace.yaml` (from
[`plugins/se-harness-copilot/templates/workspace.yaml`](./plugins/se-harness-copilot/templates/workspace.yaml):
units, shared org context, and a `contracts:` registry), or run `/harness-init` from an empty
workspace folder with a `repos.txt` listing the repos. It clones them for you (opt-in, shows
the plan, never overwrites), then offers to bootstrap every repo in the same pass — the shared
choices get asked once, not once per repo.

### Which command, when

Run these in order the first time; after that you mostly just run `/harness-goal`.

| # | When | Command | Why |
|---|---|---|---|
| 1 | Once per project (or per workspace) | `/harness-init` | Intake: stack, methodology, org libraries, AI evals, optional guardrails. Generates `.harness/`, `AGENTS.md` and `tools/harness/`. Existing repos get scanned first. |
| 2 | Existing code, after init (and after big refactors) | `/harness-scan` | Detects stack, devops, cloud, internal libraries, conventions, AI features and shell scripts from the code; you confirm before anything is merged into the profile. |
| 3 | Once, then whenever the stack or libraries change | `/harness-conventions` | Writes per-area convention docs the agents follow and the PR gate checks. Run **library repos first** in a multi-repo product. `--refresh` re-checks stale docs. |
| 4 | After init | `/harness-bootstrap` | Opt-in companion tooling (plugins, MCP servers, Playwright, observability, AI evals, shell lint). Ends with a "Next commands" list. |
| 5 | If you chose **codebase-memory-mcp** or **CodeGraph** | `/harness-mem-codebase-memory`, `/harness-mem-codegraph` | Install (with confirmation), register, index each repo, refresh. |
| 5 | If you chose **Graphify** or **Sourcegraph** | `/harness-mem-graphify`, `/harness-mem-sourcegraph` | Graphify builds the code index (per repo, plus one merged workspace graph). Sourcegraph has no index to build: connect, verify, and see which repos the instance has. |
| 6 | If you configured **Jira / Confluence / SharePoint / NAS** sources | `/harness-mem-wiki [source]` | Synthesizes those non-code sources into the domain wiki `/harness-goal` queries. Asks before ingesting. |
| 7 | If you chose **OpenSpec** as methodology | `/harness-methodology-openspec` | Installs and initializes OpenSpec so `/harness-goal` can drive its propose/archive lifecycle. |
| 8 | If the project has **AI features** | `/harness-eval` | Approve each rubric yourself (`approve-eval-change.sh rubric <feature>`), add golden cases, run a first baseline. |
| 9 | **Every change** | `/harness-goal "<what you want>"` | The delivery loop: preflight (conventions + memory ready?), sizing, then grill → requirement → story → implement → tests → design review → AI-eval gate → PR → deploy, with 3 human approval gates. |
| 10 | When an AI feature underperforms | `/harness-eval-improve` | Proposes small candidate changes, scores each on the full case set within budget, and hands the best to you for approval. |
| 11 | Periodically (weekly, after upgrades) | `/harness-sync` | Detects drift on seven axes; refreshes only generated content. |
| 12 | To use another tool | `/harness-export` | Agents and hooks for the Copilot coding agent (`.github/`) or Cursor rules. |
| 13 | When a new plugin version is out | `/harness-update` | Updates the plugin, refreshes `tools/harness/`, then migrates `.harness/` data safely. |

You never need to remember steps 5–7: `/harness-goal`'s preflight tells you when the code
index, the domain wiki or the convention docs are missing or stale, and offers to run the
right command.

## Worked example — demo-loan-app

[demo-loan-app](https://github.com/rbhattarai/demo-loan-app) is a two-app loan product used as
this project's companion demo. `loan-webapp` (borrowers request loans) and `lending-webapp`
(lenders approve/reject them) are separate Express 5 / TypeScript apps sharing a flat-file
JSON store, syncing in real time over a webhook + SSE. That shared surface is exactly what the
contract registry is for.

```
demo-loan-app/
├── workspace.yaml              # topology: mono-repo · 2 units · 2 contracts (pre-authored)
├── docker-compose.yml          # both apps + the shared data/ volume
├── contracts/
│   ├── loan-record.md          # shared loan shape — provider: loan-webapp
│   └── notify-webhook.md       # webhook/SSE protocol — provider: lending-webapp
├── data/                       # shared JSON store — a data surface, not a unit
├── loan-webapp/                # borrower side — https://localhost:3000
└── lending-webapp/             # lender side — https://localhost:3001
```

1. **`git clone https://github.com/rbhattarai/demo-loan-app && cd demo-loan-app`** —
   `workspace.yaml` is already committed: `topology: mono-repo`, both apps as `units:`, both
   contracts registered.
2. **`docker compose up --build`** — both apps come up (`:3000`, `:3001`), syncing live over
   the webhook/SSE pair. Leave this running.
3. **`/harness-init`** at the repo root: mono-repo detection confirms the two units, asks the
   shared questions once (methodology, structural-memory driver), then loops into each app
   (stack auto-detected: Node, TypeScript, Express, EJS, Docker — you confirm). Result:
   `AGENTS.md` + `.harness/` + `tools/harness/` in each app, plus a workspace-level
   `.harness/memory/` at the root.
4. **`/harness-bootstrap`** at the repo root: installs each unit's recommended companion
   tooling (e.g. Playwright for e2e) and records it in each unit's lockfile. Optional:
   `/harness-mem-graphify` if you picked Graphify; `/harness-scan` then `/harness-conventions`
   to turn the existing code style into convention docs.
5. **`cd lending-webapp`**, then `/harness-goal "When a lender rejects a loan, they must give a
   rejection reason, and the borrower must see it on the loan-webapp dashboard"` — the
   cross-unit case:
   - **Preflight and sizing**: checks convention docs and memory, then sizes the change (two
     units, one contract field).
   - **Grill + impact map**: resolves the ambiguity (free text or picklist? required on reject
     only?); the impact map from `workspace.yaml` names both units.
   - ⛔ **Gate 1**: writes `REQ-001.md` **and** `REQ-001/workspace-plan.md` (one row per unit),
     blocked until you run `approve-requirement.sh REQ-001`, which approves both at once.
   - **`workspace-orchestrator`** works the plan: implements the `lending-webapp` row, then the
     `loan-webapp` row, in isolated worktrees with unit/integration tests.
   - **Contract impact, automatically**: adding `rejectionReason` to the loan record makes
     `contract-check.sh` flag `loan-webapp` as an impacted consumer.
   - **Integration check**: brings up `docker-compose.yml` from the combined result — passing
     each unit's tests isn't the same as the SSE sync working end to end.
   - **Design review**: the read-only reviewer checks the merged diff for scope creep, dead code
     and design smells before the PR.
   - ⛔ **Gate 2** (PR evidence: both rows, integration result, review findings) → ⛔ **Gate 3**
     (deploy approval) — the same hook-enforced mechanism as a single-repo goal.

Full walkthrough with exact commands and smaller single-unit goals to try first:
[`docs/demo/README.md`](./docs/demo/README.md).

### Commands

| Command | What it does |
|---|---|
| `/harness-init` | Intake interview (+ scan for existing repos) → generates all per-project artifacts; clones/loops a whole workspace in one pass |
| `/harness-scan` | Brownfield detection: evidence collector → confirm → merge into profile; workspace-wide in one pass |
| `/harness-conventions` | Per-area convention docs (rules, internal-library catalog, golden examples) that agents load before writing code and the PR gate reviews against |
| `/harness-bootstrap` | Recommends companion plugins/CLIs/MCP servers, AI evals and shell lint from your profile; opt-in install + lockfile; workspace-wide in one pass. `--reconfigure <observability\|memory\|methodology\|evals>` revisits an earlier choice |
| `/harness-goal` | The goal loop: supervisor over the agent roster, 3 hook-enforced approval gates, resumable run state |
| `/harness-eval` | AI evals for the project's own AI features: different-family judge, golden cases, budget-capped runs, transcript review, judge calibration, promotion to regression, the REQ eval gate, and harness-check |
| `/harness-eval-improve` | Proposes small changes to an AI feature, scores each on the full case set, and hands the best to a human for approval before anything is applied |
| `/harness-sync` | Seven-axis drift detection → diff-first report → confirmed refresh of generated content; re-asks decisions you deferred |
| `/harness-update` | Update the plugin (marketplace first, GitHub fallback), refresh `tools/harness/`, then migrate `.harness/` data — backup, rollback, hand-edits preserved |
| `/harness-export` | Agents + hooks for the Copilot coding agent (`.github/`) or Cursor rules, with a capability report |
| `/harness-methodology-openspec` | Install/init OpenSpec where chosen; `/harness-goal` drives its propose/archive lifecycle |
| `/harness-mem-wiki` | Synthesize Jira/Confluence/SharePoint/NAS documents and video into the workspace-level domain wiki |
| `/harness-mem-graphify` | Build/maintain Graphify structural-memory indexes — per repo, and merged at workspace level; app-only graphs, and an opt-in git post-commit hook keeps them fresh |
| `/harness-mem-codegraph` | Install, index and refresh the CodeGraph driver (confirms install and telemetry first) |
| `/harness-mem-codebase-memory` | Install, index and refresh the codebase-memory driver, with optional cross-repo linking |
| `/harness-mem-sourcegraph` | Connect the Sourcegraph driver (Cloud or self-hosted), verify it, and report which repos the instance has indexed |

## Documentation

- **[GitHub Copilot setup guide](./docs/setup-guide-copilot.md)** — CLI plugin, coding agent,
  VS Code, enterprise rollout, worked examples, extending and publishing
- **[Surface matrix](./docs/interop-matrix.md)** — component × Copilot surface support, plus
  verified schema notes in [`docs/copilot/`](./docs/copilot)
- **[Demo walkthroughs](./docs/demo/README.md)** — over the companion
  [demo-loan-app](https://github.com/rbhattarai/demo-loan-app) repo
- **[Workspace-orchestration plan](./docs/workspace-orchestration-plan.md)** — the impact map,
  `workspace-plan.md`, the `workspace-orchestrator` agent, and the combined integration check
- **[Evals](./evals/README.md)** — regression evals for the harness's own prompts and hooks:
  which layer to run after which edit
- **[Changelog](./CHANGELOG.md)**

## Status

**v1.7.0** (in step with upstream se-harness v1.7.0): sixteen commands, a 13-agent roster, a
396-test suite and 253 offline eval cases in CI. v1.7.0 has the fixes from upstream's second full
trial install, a fresh clone of the same two-app mono-repo:
- the run log needs evidence: `run-state.sh` accepts `done` only after `started`, needs
  `--evidence` for the phases that produce something, and needs a reason for `skipped`/`failed`;
  gate 3 can be not-applicable when nothing deploys;
- the approval guard reads only shell code, so commit messages and heredoc text don't trip it;
- `contract-check.sh` matches globs, covers `kind: shared-data` files and reads CRLF manifests;
- new scripts: `render-template.sh` (renders AGENTS.md from the profile), `yaml-flat.sh` (a YAML
  reader `workspace-validate.sh` now uses, with a `--profile` mode) and `transcribe.sh` (video);
- a `verify:` recipe in the profile, setup on its own branch and PR, size-S goals on the direct
  path, and guardrail violations in existing code listed under "Needs fixing".

v1.6.0 had the fixes from upstream's first full trial install:
- a git **post-commit hook** that keeps Graphify's graph fresh after every commit, the user's included;
- app-only graphs, and Graphify never calls an LLM unless `memory.graphify.llm_labels: true`;
- intended contract changes declared in the REQ (`## Contract changes`) and covered by the approval;
- a stable approval launcher (`tools/harness/se-harness.sh`), and `/harness-goal` commits the
  approval record and the memory log itself;
- `--unit <name>` on `/harness-scan`, `/harness-conventions` and `/harness-bootstrap` for per-app runs
  from the workspace root;
- tighter question design (four options at most), bootstrap checks (ports, secrets, formatter,
  credentials) and a goal-loop preflight (tracker login, branch base).

Upstream v1.5.1 added **EGM** (Elephant-Goldfish Model) as a methodology. EGM doesn't support
Copilot CLI, so this edition never offers or installs it: the registry lists it as unavailable, and a
workspace manifest shared with Claude Code users that says `methodology: egm` stays valid, with
`/harness-goal` saying so once and running its built-in loop.

v1.5.0 added AI evals for the projects the
harness sets up (`/harness-eval`, `/harness-eval-improve`), human-only requirement approval with
REQ-scoped gates, run state, the shared structural-memory skill, the read-only reviewer and its
design-review step, and shell lint with a `bash -n` fallback. See [CHANGELOG.md](./CHANGELOG.md).

**Evals:** layer 1 (offline, free) passes and runs in CI; cases that need the private fixture
snapshots run locally and report `skip` in CI. Layers 2–3 drive `copilot -p` but have **not yet
been run against a live Copilot session** — see [`evals/README.md`](./evals/README.md).

The structural-memory and methodology bake-offs are open by design — pick one, defer, or mix
per project. Graphify and OpenSpec are the reference implementations with real `/harness-goal`
integration; BMAD and Spec Kit install but don't change `/harness-goal`'s behavior yet.

## Repo layout

```
.github/plugin/marketplace.json       # this repo IS a Copilot plugin marketplace
plugins/se-harness-copilot/           # the plugin (source of truth)
  plugin.json  hooks.json
  agents/                             # 13-agent SDLC roster (*.agent.md)
  commands/                           # the sixteen /harness-* commands
  skills/                             # harness skills (structural-memory, requirement-grill,
                                      # wiki-*, ...) + each /harness-* command as a skill
  scripts/                            # gate-check (+ irreversible-cmd classifier), approval-guard,
                                      # approve-requirement, se-harness (launcher), hook-input, run-state, org-validate,
                                      # memory-log, contract-check, eval-run (+ evalkit/),
                                      # lint-shell, copilot-hook-adapter, workspace-*,
                                      # render-block, render-template, yaml-flat, migrate
                                      # (+ migrations/), doc-extract, transcribe,
                                      # graphify-update-hook (+ install-graphify-git-hook), ...
  registry/                           # profile → plugin mappings (recommender data)
  templates/                          # profile/env/requirement/AGENTS/mcp/workspace/hooks,
                                      # memory seeds, conventions, evals scaffold, fragments
docs/                                 # setup guide, surface matrix, Copilot schema notes, demo guide
tests/run-tests.sh                    # test suite run in CI
evals/                                # regression evals: layer 1 offline, layers 2-3 model-backed
```

## Contributing

Edit `plugins/se-harness-copilot/` directly and run `bash tests/run-tests.sh`. Touched a prompt
or a hook script? Also run `bash evals/run-evals.sh` (layer 1, offline and free); which layer to
run after which edit is in [`evals/README.md`](./evals/README.md). Changed a `*.sh` file? Run
`bash plugins/se-harness-copilot/scripts/lint-shell.sh`. See [CONTRIBUTING.md](./CONTRIBUTING.md).
Verify manifests against the
[Copilot plugin docs](https://docs.github.com/en/copilot/reference/copilot-cli-reference/cli-plugin-reference)
before releasing — the schemas evolve quickly.
