---
description: Recommend and install the harness components matching this project's profile — methodology, stack plugins, MCP servers, observability, AI evals, and shell lint — opt-in per item, recorded in the lockfile. `--reconfigure <topic>` revisits an earlier choice.
argument-hint: [--dry-run] [--reconfigure <observability|memory|methodology|evals>] [--unit <name>]
---

# /harness-bootstrap — Phase 3 generator

Turn the profile into an installed harness. **Composable, opt-in** (the ECC lesson: users
cherry-pick; never install everything). Read `--dry-run` from `$ARGUMENTS`: if present, produce
the recommendation manifest and stop before installing anything. `--reconfigure <topic>` in
`$ARGUMENTS` → skip the manifest entirely and go to **Reconfigure mode** (after Step 0).

## How to ask (every question in this command)
AskUserQuestion shows at most **four options** plus its own automatic **Other**. Live trials hit
each of these, so:
- **Never more than four options.** Split by group or ask a follow-up; never drop a real choice
  to make room.
- **No option that means "type in Other"** (e.g. "Add or reword (type in Other)"): Other already
  is that. Say in the question text what to type there.
- **No "None" option in a multiSelect**: it can be ticked together with real choices. Selecting
  nothing means none; say so in the question text.
- **Short questions.** One or two sentences. Put evidence, tables and long descriptions in your
  message before the question, and keep each option's description to one line.
- **Each option says what it does, so the user can choose from the question alone.** Use the
  consequence, not a label ("Scaffold evals/ now: no cost until you add a feature", not "Now"). If
  an option needs more than a line (what it installs, what it costs, what it changes later), explain
  it in your message *before* the question. A live trial's user had to ask for the eval options in
  full, and the question was asked twice.

## Tools: the shipped scripts, not your own
Write and check harness files only with the plugin's scripts:
- `render-template.sh` renders AGENTS.md, and `render-block.sh` splices the result.
- `yaml-flat.sh` reads a profile or manifest; `workspace-validate.sh` (`--profile` for one profile) checks them.
- `run-state.sh` and `doc-extract.sh` do what their names say.

Don't write python or node generators, or ad-hoc `assert` edit scripts, for these files. A live trial
did, and one of them mishandled a template section. For anything else that needs python, first check that
`python -c pass` really runs: on Windows `python` is often the Microsoft Store stub, and PyYAML is
often missing.

## `--unit <name>` — run for one unit from the workspace root
Lets a session opened at a workspace or mono-repo root run this command for one unit, without
the user typing `! cd <unit>` first. Resolve it before Step 0:
1. Find `workspace.yaml` here (or in `..`). Match `<name>` **exactly** against each unit's `name`
   or `path` (a trailing `/` ignored). Never fuzzy-match: a live trial typed `loan-app` for
   `loan-webapp` and it went through. No exact match → list the units (name → path) and ask which
   one, or stop.
2. A unit with `repo:` and no `path:` (multi-repo) resolves to its clone directory; if it isn't
   cloned, say so and stop.
3. Run every step for that unit: read and write its `.harness/`, `AGENTS.md` and other
   files under its directory, and start each shell command with `cd "<unit-dir>" && …` (a
   session's working directory isn't the unit's). Say once which unit you are working on.
4. Without `--unit`, behaviour is unchanged.

## Step 0 — Guard & workspace scope
`.harness/profile.yaml` in the current directory → normal per-repo run, continue at Step 1,
nothing below applies. Missing, but `workspace.yaml` or `repos.txt` is present instead → this
is a **workspace root**, not a repo to bootstrap directly:

1. Ask once (AskUserQuestion): run across **every** declared/listed unit that's already
   bootstrapped (has its own `.harness/profile.yaml`), **specific units** (name them), or let
   you **suggest** units — propose any unit with a profile but an empty `components:` in its
   `.harness/agentstack.lock` (never bootstrapped) or a `pending-manual` status worth
   re-checking, and confirm the proposed list before proceeding. Never default to "every unit"
   without asking.
2. Skip and report any listed unit that has no `.harness/profile.yaml` yet — point at
   `/harness-init` for it; never attempt to bootstrap an un-initialized unit.
3. For each chosen unit, in order: `cd` into it and run Steps 1-6 of this same command,
   directly — same "continue the flow yourself" approach as `/harness-init` Step 1b. Each
   unit's recommendation manifest is its own (stack-driven) — unlike `/harness-init`'s
   methodology/structural-memory choices, nothing here is shared across units, so there's no
   "ask once" shortcut; Step 2's selection still happens per unit.
4. Once every chosen unit is done, report one consolidated table across all of them — unit |
   installed | pending-manual | declined — in addition to each unit's own Step 6 report.

Neither `.harness/profile.yaml` nor a workspace manifest/inventory present → tell the user to
run `/harness-init` first and stop.

## Reconfigure mode — `--reconfigure <topic>`
Revisit a choice made earlier without re-running anything else. Topics: `observability`,
`memory` (the structural-memory driver), `methodology`, and `evals`. No/unknown topic → list the four and
stop. Only that topic's profile fields and components are touched — never the rest of the manifest.

1. Run `bash tools/harness/decision-review.sh` and show the topic's row in words:
   "**Currently:** Langfuse @ http://localhost:3000 — configured 2026-10-13" (or `declined`,
   `deferred`, `unset`). If its detail says `.env.harness: missing …`, say what that means for the
   surface in use (names only; never read or print a secret value): Copilot CLI needs those two
   variables there.
2. Ask (AskUserQuestion): **Keep it** / **Change it** (list the registry's alternatives, current one
   marked) / **Turn it off** (`declined`) / **Decide later** (`deferred`). Keep → say so and stop.
3. Change, by topic:
   - **observability** → run **Observability setup** below with the new provider. If it replaces
     an installed provider, say the old plugin stays installed (propose the removal command, never
     run it).
   - **memory** → write `memory.structural_driver` (and `shared.memory.structural_driver` if the
     user wants the workspace default changed); Graphify → hand off to `/harness-mem-graphify`,
     codebase-memory-mcp → `/harness-mem-codebase-memory`, CodeGraph → `/harness-mem-codegraph`,
     Sourcegraph → `/harness-mem-sourcegraph connect` (also how to change the URL, endpoint or auth later), others → this
     command's Step 3 install for that one driver.
   - **methodology** → write `methodology` (a value that differs from the workspace default gets
     the trailing "documented exception" comment); OpenSpec → hand off to
     `/harness-methodology-openspec`; BMAD → this command's Step 3 plugin install for that one
     entry; Spec Kit → its CLI install. The choices are se-harness (built-in) / OpenSpec / Spec Kit /
     BMAD. EGM is never offered: it doesn't support Copilot CLI. Remind that only se-harness
     (built-in) and OpenSpec are delegated to by `/harness-goal`.
   - **evals** → ask which part changes: product evals on/off, adapters (add or remove), judge
     (provider/model/family — re-apply the different-family rule from `/harness-init` Step 6b), or
     budget. Opting in sets `status: configured` and keeps `configured: false` until Step 4c
     validates the scaffold; opting out sets `status: declined` and `configured: false`. Write
     `profile.yaml`'s `evals:` block and the matching keys of `<evals.dir>/eval.config.json`
     (`judge`, `budget_usd`, `adapters`), then run **Step 4c** for any newly added adapter only. A
     removed adapter's files under `evals/adapters/<name>/` and its package stay; propose the
     removal command, never run it.
4. At a workspace root (no `.harness/profile.yaml`, but `workspace.yaml`): change the `shared:`
   value once, then list any unit whose own profile deviates (they keep theirs unless the user
   says otherwise) — don't loop every unit.
5. Re-render AGENTS.md blocks (Step 4 item 4, including the exit-3 hand-edit rule), then
   record in the lockfile (Step 5) and report (Step 6). `--dry-run` → show what would change and stop.

## Observability setup
Shared by Step 2 and Reconfigure mode; `<p>` = the chosen entry in the registry's
`observability.providers`. Pick the `copilot` branch of
`<p>.surfaces` (a provider with `kind: plugin` or `manual` has no surfaces: use its own fields).

1. **Host** (non-secret). Offer `<p>.host_default` first, then the `host_note` alternatives, then
   "other URL". Self-hosted Langfuse is plain `http://localhost:3000` unless TLS sits in front of it —
   don't "upgrade" it to https. Dash0 has no default (hosted): ask for its OTLP URL. Other: ask if needed.
   **Port check before offering a localhost host.** A live trial was offered Langfuse on
   `localhost:3000` while the app itself ran on 3000, and needed a whole extra REQ to move the app.
   Before offering any `http://localhost:<port>`, collect the ports this workspace already uses:
   `workspace.yaml` (units' and components' text, e.g. "port 3000"), each unit's `package.json`
   scripts (`--port`, `PORT=`), `.env*.example`, `vite.config.*` / `angular.json` /
   `launchSettings.json` / `application*.yml` server ports, and `docker-compose*.yml` host ports; and
   whether something listens there now (`curl -s -o /dev/null -w '%{http_code}' http://localhost:<port>`,
   any answer but `000` means taken). On a clash, don't offer the default as is: offer the same
   service on a free port instead (self-hosted Langfuse: map it in its docker-compose,
   `"3100:3000"`, and use `http://localhost:3100`), name the app that holds the port, and record
   the chosen port in the host.
2. **Record the decision** in `.harness/profile.yaml` (and `shared.observability` if the user
   agreed): `observability: {status: configured, provider: <p>, host: <host>, decided: <today>}`.
3. **Set it up for this surface** — never ask for a key in chat, never put one in a committed file:
   - **Copilot CLI, Langfuse** (`surfaces.copilot`): there is **no plugin** — Copilot exports
     OpenTelemetry natively and Langfuse is an OTLP backend. Make sure `.env.harness` (the workspace
     root's when the choice is shared, else this repo's; create it from the matching template if
     missing) has empty `LANGFUSE_PUBLIC_KEY=` / `LANGFUSE_SECRET_KEY=` lines (append only, never
     touch existing values) and tell the user to create the keys in Langfuse (project settings → API
     keys) and fill them in themselves. Then tell them to start Copilot from a shell that ran
     `eval "$(bash tools/harness/langfuse-otel-env.sh)"` (or put the printed lines in
     their shell profile — warn that the header is the secret in base64). Offer
     `--capture-content` separately and explain it is opt-in: it stores prompts, responses and tool
     arguments in Langfuse. Record a component of kind `config` (status `installed` once they confirm
     the variables are exported, else `pending-manual`).
   - **Copilot CLI, Dash0**: no plugin exists and the OTLP wiring is unverified — record provider +
     host, install nothing, `pending-manual`, and point at Dash0's docs.
   - **Other**: install nothing.
4. **Optional reachability check** (non-fatal): if `<p>.health_path` exists and the host is local
   (`localhost`/`127.0.0.1`), offer `curl -s -o /dev/null -w "%{http_code}" <host><health_path>` —
   200 means the server is up. Skip remote hosts unless the user opts in (it's a network call).
## Step 1 — Build the recommendation manifest
Read `.harness/profile.yaml` (guard: must exist — run `/harness-init` first) and
`tools/harness/registry/recommendations.json`. Map profile → components:

- `methodology` → its entry (plugin or CLI install) — `se-harness` ("se-harness (built-in)" to
  the user) has a `kind: native` registry entry, nothing to install; skip it silently, no
  manifest row
- each `stack.*` value → its `plugins` list (skip entries with empty lists; surface their
  `note` so the user knows why nothing is recommended)
- `cloud` → its plugins
- `always` + `testing.e2e` → recommended for every project
- **domain wiki** (not a plugin) → if `workspace.yaml`'s `shared:` has any configured non-code
  source (`jira_project`, `confluence_spaces`, `sharepoint_sites`, `nas_doc_paths`,
  `nas_video_paths`) and the workspace wiki has no pages for it: add one row, "Build the domain
  wiki from <sources> (`/harness-mem-wiki`)". **Not recommended by default and never run inline**
  — it needs MCP credentials in the workspace `.env.harness`, can take long, and asks for
  confirmation per source. If selected, don't run it; list it under "Next commands" in Step 6
  with the sources named. No configured source → no row.
- **conventions** (not a plugin — a harness setup step) → if the repo has source code and
  `org.convention_docs` is empty, or any doc is `draft`/`stale`, add one row: "Capture coding
  conventions + internal-library catalog (`/harness-conventions`)". Recommended by default.
  Skip the row when every doc is `confirmed`.
- **AI evals** (the built-in runner plus optional adapters, not a plugin). Read `profile.yaml`'s
  `evals:` block; no block means `status: unset`:
  - Always offer harness-check (deterministic, free, no model calls), recommended unless
    `evals.harness_check` is false.
  - Product evals:   `configured` → recommend scaffolding the selected setup; `unset` → offer, recommend
    when `evals.ai_features` is non-empty or scan evidence confirms an AI SDK call; `deferred` →
    offer neutrally; `declined` → no row and report once.
  - **No AI feature yet** (`evals.ai_features` empty, and `/harness-scan` found no LLM SDK that is
    called): the product-evals row is the scaffold only (runner + empty `evals/`). Add no judge, no
    adapter rows, no eval CI row, no eval dependency and no judge-key secret; say they come with the
    first AI feature's REQ (`/harness-eval new-feature`).
  - Add one adapter row for each name in `evals.adapters`, using its `evals.adapters.<name>`
    registry entry. Never infer additional selections. Offer eval CI separately for configured
    product evals with at least one AI feature, on GitHub Actions; PR runs use code checks only, no paid judge.
- **shell lint** (not a plugin) → if scan evidence reports `SHELL SCRIPTS count` > 0, add one
  row from `lint.shell` in the registry, recommended by default. Report whether ShellCheck is
  already on PATH; no scripts means no row.
- `observability` → run `bash tools/harness/decision-review.sh` and read its
  `observability` row (it resolves this repo's profile, then the workspace default). Never ask a
  question that was already answered:
  - `configured` → no question. Add that provider's `observability.providers.<provider>` entry to
    the manifest, labeled "chosen earlier (<decided date>)", and say the choice can be changed
    with `--reconfigure observability`.
  - `declined` → skip silently; one line in the Step 6 report: "observability: declined on
    <date> — `/harness-bootstrap --reconfigure observability` to change".
  - `unset` or `deferred` → ask once via AskUserQuestion: **Langfuse** / **Dash0** / **Another
    backend** / **Not yet** (records `deferred` — `/harness-sync` asks again) / **No thanks**
    (records `declined` — never re-asked). Run **Observability setup** below for a provider; for
    the last two just record the status in `profile.yaml`'s `observability:` block with today's
    date. If a workspace manifest exists, offer once to write the answer to
    `shared.observability` so every unit inherits it (same scoped-configuration rule as
    `/harness-init`'s methodology choice).
- `sources`: Jira/Confluence set → `atlassian`; GitHub remote detected → `github`;
  `org.conventions_url` on Figma-backed design orgs → `figma`
- `memory.structural` → first check `profile.yaml`'s `memory.structural_driver` (and
  `workspace.yaml`'s `shared.memory.structural_driver` if a workspace manifest exists) — if
  `/harness-init` Step 6 already recorded a non-null choice, skip the question entirely and
  add that one driver's install command straight to the manifest as `kind: cli`, labeled
  "chosen at init." Only if it's still `null`/unset, ask fresh: note the A7 bake-off; offer
  codebase-memory-mcp (`/harness-mem-codebase-memory`), one of the two unrelated "CodeGraph" projects
  (codegraph-ai/CodeGraph or colbymchenry/codegraph — disambiguate by repo, not name;
  `/harness-mem-codegraph`), or
  Graphify (Graphify-Labs/graphify — CLI + `/graphify` skill, not MCP-first: `uv tool install
  graphifyy` then `graphify install --project`), **Sourcegraph** (remote MCP, Cloud or self-hosted —
  see Step 3b — `/harness-mem-sourcegraph` asks the connection questions and records `memory.sourcegraph`), or defer
  — asked the same way as `/harness-init` Step 6: the four drivers are the four options and defer
  goes through Other, so no driver is dropped by the four-option limit

Present as a table: **component | why (profile key that triggered it) | source | install method**.
Never recommend a name not present in the registry file — gaps are stated, not improvised.

## Step 2 — User selection
Show the Step 1 table first, then ask. Default-recommend the `always` group, the conventions row and
the shell-lint row; everything else neutral. The manifest has far more rows than one question can
hold (four options at most; a live trial got one long multi-select wall instead):
1. One single-select question: **Install the recommended set** (recommended; name the rows in the
   option description, in a few words) / **Choose group by group** / **Skip installing for now**.
2. Only for "group by group": one multiSelect per group that has rows (methodology / stack / cloud /
   core / observability / memory / conventions / evals / lint), at most four rows per question (split a
   bigger group), up to four questions per AskUserQuestion call. Skip groups with no rows.
3. Questions that a row needs anyway (the Graphify update hook, the memory driver) ride along in the
   same batch, so the user answers once.

## Step 3 — Install (only selected items)
For each selected component, by `kind`:
- **plugin**: try the CLI first —
  `copilot plugin marketplace add <marketplace>` (third-party only) then
  `copilot plugin install <plugin>`. If the `copilot` CLI is unavailable in this environment,
  print the exact commands for the user to run and mark the item `pending-manual` in the lockfile.
- **cli**: run the registry's `install` command verbatim (confirm with the user first — it
  executes third-party code). **Exception: the Graphify component.** Don't run its bare
  `uv tool install graphifyy` here — hand off to `/harness-mem-graphify` instead (confirm
  first, same as any third-party install). It owns the fuller gated sequence this step doesn't
  (Python/uv prerequisite checks, an org's private package index from
  `shared.package_index` if set, the first index build, and the lockfile record) — running
  the bare command here would both duplicate and undercut it. **Exception: codebase-memory-mcp and
  CodeGraph.** Same reasoning — hand off to `/harness-mem-codebase-memory` / `/harness-mem-codegraph`
  (confirm first): they own the install-with-confirmation, explicit client registration (the
  installers otherwise auto-configure many clients), per-repo indexing and refresh, and CodeGraph's
  variant and telemetry choices. **Exception: the OpenSpec
  component.** Same reasoning — hand off to `/harness-methodology-openspec` instead of the bare
  `npm install -g` command; it owns the gated install-plus-`openspec init` sequence and the
  lockfile record, and it's what `/harness-goal` later expects to find already set up.
- **shell lint**: if `tools/harness/lint-shell.sh --which` finds ShellCheck, install nothing.
  Otherwise confirm before running `bash tools/harness/install-shellcheck.sh`. Exit 0 means
  `installed`; exit 4 means continue with the syntax-only `bash -n` fallback, notify the user,
  and record `fallback`. Never use sudo or claim the fallback is ShellCheck.
- **eval-adapter**: defer installation and configuration to Step 4c item 5, after the eval
  scaffold exists. Confirm third-party installs and use the project's package manager or virtual
  environment. If there is no project environment, print the exact command and record
  `pending-manual`. Check current docs for entries marked unverified; do not invent commands.
- **mcp**: render the needed entries from `tools/harness/templates/mcp.json.tmpl` into the project's
  `.mcp.json` (merge — never clobber existing servers; secrets stay `${VAR}` references
  to `.env.harness`).
- **Credentials a plugin's MCP server reads from the environment.** Some plugins' servers put an
  environment variable straight into a header, and an unset variable fails as a bad auth header,
  not as a clear "missing token". In a live trial the official `github` plugin
  (`Authorization: Bearer ${GITHUB_PERSONAL_ACCESS_TOKEN}`) failed that way and the agent fell back to
  `gh`. After installing such a plugin, check the variable is set in this session's environment
  (`[ -n "${GITHUB_PERSONAL_ACCESS_TOKEN:-}" ]`, never print its value). If it isn't, tell the user
  to set it in the shell profile Copilot starts from (for GitHub, with the `gh` CLI logged in:
  `export GITHUB_PERSONAL_ACCESS_TOKEN="$(gh auth token)"`) and to restart the Copilot CLI session; record the
  component `pending-manual` until then. Say that `gh` works meanwhile.

## Step 3a — Keep the project's own format checks green
The harness adds files the project's formatter never saw (`.harness/`, `tools/harness/`, `evals/`,
`AGENTS.md`, `.github/hooks/`, `graphify-out/`). In a live trial the app's `prettier --check` failed on
them, and on CRLF working copies (`core.autocrlf=true` on Windows), until the user fixed it by hand.
Per unit:
1. **Prettier configured** (a `.prettierrc*`, a `prettier` key in `package.json`, or a script that runs
   `prettier --check`): keep this managed block in the unit's `.prettierignore` (create the file if
   missing; replace only the block, keep the user's lines):
   ```
   # >>> se-harness (managed by /harness-bootstrap; edit outside this block)
   .harness/
   tools/harness/
   .github/hooks/
   <evals.dir>/
   graphify-out/
   AGENTS.md
   *.seaa.*
   # <<< se-harness
   ```
   Leave `<evals.dir>/` out when no evals were scaffolded. Other formatters that check every file
   (e.g. markdownlint, Biome, dprint): add the same paths to their ignore file the same way.
2. **Line endings** (Windows, or `git config core.autocrlf` is `true`): the harness writes LF. Offer
   (recommended) a managed block in the repo's `.gitattributes` so its files stay LF in every
   working copy and stop showing "LF will be replaced by CRLF" warnings:
   ```
   # >>> se-harness (managed by /harness-bootstrap; edit outside this block)
   .harness/** text eol=lf
   tools/harness/** text eol=lf
   *.sh text eol=lf
   AGENTS.md text eol=lf
   # <<< se-harness
   ```
   **The app's own files** can fail the same way: the repo stores LF, the Windows checkout has CRLF
   (`git ls-files --eol` shows `i/lf w/crlf`), and the formatter wants LF. A live trial left
   `prettier --check` red on every app file, and the goal loop later accepted that as a "known
   issue", so a failing check became normal. When you see it, ask once (AskUserQuestion), with
   the consequence in each option:
   - **Make the repo LF everywhere** (recommended when the team's tools are fine with LF): add
     `* text=auto eol=lf` *above* the managed block. Existing files keep CRLF in this working copy
     until they're checked out again; if `git status` is clean, offer to refresh them now with
     `git rm -r --cached -q . && git reset -q --hard` and say plainly that this rewrites every
     tracked file in the working copy. Never run it on a dirty tree.
   - **Let the formatter accept either** (`"endOfLine": "auto"` in the Prettier config). It's
     the smallest change, and the files stay as they are.
   - **Leave it**: the format check stays red, and the goal loop will report that as a failure.
   Make only the change the user picks; it's their config.
3. Run the project's format check once (if it has one) and report the result. Show the blocks you
   wrote; don't commit them unasked.

## Step 3b — Sourcegraph (only if `memory.structural_driver` is sourcegraph)
Nothing is installed and nothing is indexed by se-harness: Sourcegraph hosts the MCP server and the
index. Hand off to **`/harness-mem-sourcegraph`** (confirm first, same as the Graphify hand-off) — it
owns the connection questions, the `.mcp.json` / user-scope / Copilot wiring, the verify step and the
per-repo coverage report. In a workspace run it once for the whole workspace (the instance is
org-wide; it asks about registration scope once, not per unit). Record the component in each unit's
lockfile as `kind: mcp`, status `pending-manual` until `/harness-mem-sourcegraph verify` has proved the
connection.

## Step 4 — Wire the harness pieces
1. Confirm the se-harness **agents roster** is active (ships with this plugin — architect,
   reviewer, story-writer, implementers, db-engineer, unit/integration testers, e2e
   planner/generator/healer, release-manager). Offer to copy any of them into `.github/agents/` **only if** the
   user wants project-specific tuning (copied agents override plugin versions and stop
   receiving updates — say so).
2. Project-specific quality gates beyond the built-ins (gate-check, org-validate): point the
   user at the `hookify` plugin for authoring extra rules as hooks.
3. **Graphify selected and installed this run**: the post-commit update hook is part of the
   Graphify setup, not a leftover "optional" item for the end report. Ask about it in the same
   confirmation as the `/harness-mem-graphify` hand-off, recommended. On yes, wire it with
   `/harness-mem-graphify`'s **"Post-commit update hook"** section, which has the exact steps.
   It is a git `post-commit` hook, so it sees the user's own commits as well as the agent's, and
   it only runs the cheap incremental `graphify update . --no-cluster`, in the background. It is opt-in
   per repo (ECC "composable" doctrine), never bundled into the plugin's own global hooks.json.
   Say plainly that it keeps each unit's graph fresh but not the merged workspace graph: that
   still needs `/harness-mem-graphify` with no `repo_name`.
4. **Shell lint** (if selected): copy `tools/harness/lint-shell.sh` and
   `tools/harness/install-shellcheck.sh` from the plugin bundle into the vendored scripts if
   missing; never overwrite edited files. Set `lint.shell.enabled: true`. Run
   `bash tools/harness/lint-shell.sh` once and report the count of findings without fixing them
   unasked. With shellcheck missing it prints a NOTICE and runs `bash -n`; it repeats that NOTICE on
   every run and writes `.harness/state/lint-shell.json` (`"checker": "bash -n"`), so the fallback is
   never silent. If the project has GitHub Actions CI, offer (neutral) a job running
   `bash tools/harness/lint-shell.sh --strict` — shellcheck ships on `ubuntu-latest`, and `--strict`
   makes CI fail rather than quietly fall back.
5. Re-render AGENTS.md blocks via
   `bash tools/harness/render-block.sh <target> <block-file>`, with the block from `render-template.sh --inner` exactly as `/harness-init` Step 7 item 6 shows (never rendered by hand) so the generated
   block reflects what's now installed.
   If it exits **3**, the generated block was hand-edited since the last render and was left
   untouched (`<target>.seaa.proposed` holds the new version): show the user a diff of the two,
   and ask keep-mine / take-new / merge. Only on take-new re-run with `--force` (the edited block
   is saved to `<target>.seaa.bak`). Never pass `--force` without asking.

## Step 4b — Conventions (only if selected in Step 2)
Run the `/harness-conventions` flow directly, in this same run, for this repo (for a workspace,
once per unit; docs for an internal library shared by several units are written once at the
workspace root). It is interactive by design — it asks you to confirm rules — so tell the user
up front that this part takes a few minutes. If they declined it, say it can be run any time and
that `/harness-goal` will offer it again when a goal touches an area without a confirmed doc.

## Step 4c — AI evals (only for selected rows)
All operations are additive; never overwrite user-owned eval files.

1. If product evals are selected, run `bash tools/harness/eval-run.sh scaffold`. It creates
   `evals/` from the bundled template. If an unrelated `evals/` directory already exists, use
   `bash tools/harness/eval-run.sh --dir .harness/evals scaffold`; never mix the harness files
   into an existing eval framework.
2. For each confirmed `evals.ai_features` entry, create the feature with
   `bash tools/harness/eval-run.sh new-feature <name> --kind <kind> --family <model_family> --target-cmd "<command>"`.
   Add a small project adapter only if none exists. Leave first golden cases to
   `/harness-eval add-case` or the `/harness-goal` story step.
3. Record judge provider/model/family, `allow_same_family`, key environment-variable name,
   budget, and selected adapters in `<evals.dir>/eval.config.json`; ensure `.env.harness` has an
   empty line for the key variable. Run `bash tools/harness/eval-run.sh validate` and resolve
   errors before reporting setup complete.
4. Ask the human to review each rubric and run
   `bash tools/harness/approve-eval-change.sh rubric <feature>` in their own terminal. Never
   run it as the agent or edit `.harness/approvals/evals/`; the approval guard blocks this.
5. Install only selected adapters, following the registry's `configure` guidance; verify current
   docs first for entries marked unverified. Add config under `<evals.dir>/adapters/` so each
   adapter uses the same cases and target as the built-in runner. Keep keys in `.env.harness`.
6. If harness-check is selected, run `bash tools/harness/eval-run.sh harness-check`. Fix hook
   wiring if it fails; never mark it installed while checks fail.
7. If eval CI is selected, copy
   `tools/harness/templates/evals/ci/github-actions-evals.yml` to
   `.github/workflows/evals.yml` without overwriting an existing workflow. Vendor
   `eval-run.sh`, `eval-approval.sh`, and `evalkit/` into `tools/harness/`.
8. Re-render the AGENTS.md generated block with the eval guidance from
   `tools/harness/templates/AGENTS.md.tmpl`, then record eval choices in `profile.yaml`.
   Set `evals.configured: true` only after product eval files are scaffolded and validated.

## Step 5 — Record in the lockfile
Update `.harness/agentstack.lock`: for every component — name, source, version (if known),
install method, status (`installed` / `pending-manual` / `declined` / `deferred` / `fallback`),
date. `fallback` records a failed ShellCheck install and syntax-only `bash -n` use; `/harness-sync`
re-offers installation. Declined items are recorded too, so `/harness-sync` doesn't re-nag about
them; `deferred` means "not yet" and
`/harness-sync` asks again. Decisions that aren't components (observability: none / not yet) live
in `profile.yaml`'s `observability:` or `evals:` block — the lockfile alone can't carry them.
Record `se-harness-evals` (native scaffold), `harness-check` (native, with the date of its last
pass), and one `eval-adapter` component per selected adapter.

## Step 6 — Report
Installed / pending-manual / fallback / declined table; exact manual commands for anything pending.
If shell lint is `fallback`, repeat it above the table: "shellcheck didn't install — shell lint is
syntax-only (`bash -n`) until you run: <command>".
then a **Next commands** list built from what happened, in this order, only the lines that apply:
0. **Get the setup onto the default branch first.** If the harness files aren't committed on the
   default branch yet, offer (AskUserQuestion) to commit them on a `chore/se-harness-setup` branch
   and open a PR (recommended), or to leave them for the user to commit. List the files to commit
   and the ones never to commit (`.env.harness`, `*.graphify-bak`, `graphify-out/`). Say why it
   matters: every `/harness-goal` branch starts from the default branch, so until this setup is
   merged, each REQ's PR either carries the setup commit or lacks the harness. A live trial's first
   REQ PR carried the whole setup for this reason. Never push or merge without the user's yes.
1. `/harness-mem-codebase-memory` or `/harness-mem-codegraph` — if that is the driver and the install,
   registration or first index did not complete (declined, or a unit failed).
   `/harness-mem-sourcegraph` — if the driver is Sourcegraph and the connection is not yet proved
   (`pending-manual`); `coverage` there tells you which workspace repos the instance has indexed.
   `/harness-mem-graphify` — if the structural driver is Graphify and the first index wasn't built
   in Step 3 (declined, or a unit failed); for a workspace with no `repo_name`, also the merge.
2. `/harness-mem-wiki [source]` — if non-code sources are configured and the wiki is empty
   (name the sources; remind that credentials go in the workspace `.env.harness`).
3. `/harness-conventions` — if skipped.
3b. Approve each eval rubric yourself: `approve-eval-change.sh rubric <feature>` — if product evals
    were scaffolded. Then `/harness-eval run` for a first baseline (say it costs model calls, capped
    at the budget).
4. `/harness-eval add-case` — if product evals are configured but have no golden cases yet.
5. `/harness-goal <your first goal>` — `/harness-goal` runs a preflight that re-checks 1-3 and
   offers to fix any that are still missing.
