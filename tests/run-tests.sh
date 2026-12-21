#!/usr/bin/env bash
# run-tests.sh — repo test suite: manifest integrity, version lockstep, plugin structure,
# command/skill parity, script syntax, and open-source hygiene files.
# Runs anywhere bash + python are available (CI: ubuntu-latest; local: Git Bash).
#
# usage: bash tests/run-tests.sh
#   TESTS_COUNT_FILE=<path>  (optional) write the passing-test count to <path> (for CI badge)

set -u
cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit

PY=""
for c in python3 python; do
  if "$c" -c "pass" >/dev/null 2>&1; then PY="$c"; break; fi
done
[ -n "$PY" ] || { echo "ERROR: python not found"; exit 2; }

PASS=0; FAIL=0
check() {
  local desc="$1"; shift
  if "$@" >/dev/null 2>&1; then
    PASS=$((PASS + 1))
  else
    FAIL=$((FAIL + 1)); echo "FAIL: $desc"
  fi
}

json_valid() { "$PY" -c "import json,sys; json.load(open(sys.argv[1], encoding='utf-8'))" "$1"; }
json_field() { "$PY" -c "
import json,sys
d=json.load(open(sys.argv[1], encoding='utf-8'))
for k in sys.argv[2].split('.'): d=d[k]
assert isinstance(d,str) and d.strip(), 'empty'
print(d)" "$1" "$2"; }
get_field() { awk -v f="$1" '/^---\r?$/{n++; next} n==1 && $0 ~ "^"f": " {sub("^"f": ",""); sub(/\r$/, ""); print; exit}' "$2"; }

# --- manifests: valid JSON ---
for j in .github/plugin/marketplace.json plugins/se-harness-copilot/plugin.json \
  plugins/se-harness-copilot/hooks.json plugins/se-harness-copilot/templates/copilot-hooks.json \
  plugins/se-harness-copilot/registry/recommendations.json; do
  [ -f "$j" ] && check "valid JSON: $j" json_valid "$j"
done

# --- manifests: required fields ---
for f in name version description license; do
  check "plugin.json has $f" json_field plugins/se-harness-copilot/plugin.json "$f"
done
check "marketplace.json has name" json_field .github/plugin/marketplace.json name
check "marketplace.json has metadata.version" json_field .github/plugin/marketplace.json metadata.version
check "marketplace.json has owner.name" json_field .github/plugin/marketplace.json owner.name

# --- version lockstep: plugin.json == marketplace ---
V_PLUGIN=$(json_field plugins/se-harness-copilot/plugin.json version 2>/dev/null)
V_MARKET=$(json_field .github/plugin/marketplace.json metadata.version 2>/dev/null)
check "version lockstep: plugin.json == marketplace metadata.version" test "$V_PLUGIN" = "$V_MARKET"

# --- installed plugin assets are the only templates and registry source ---
check "templates and registry are only shipped inside the plugin" \
  bash -c "test -d plugins/se-harness-copilot/templates && test -f plugins/se-harness-copilot/registry/recommendations.json && ! test -e templates && ! test -e registry"
check "agent fragments synchronized" bash plugins/se-harness-copilot/scripts/sync-agent-fragments.sh --check
for f in harness-eval.md harness-eval-improve.md; do
  check "bundled eval command exists: $f" test -f "plugins/se-harness-copilot/commands/$f"
done

# --- agents: frontmatter contract ---
for f in plugins/se-harness-copilot/agents/*.agent.md; do
  b=$(basename "$f")
  check "agent $b: frontmatter name" test -n "$(get_field name "$f")"
  check "agent $b: frontmatter description" test -n "$(get_field description "$f")"
done

# --- skills: SKILL.md with name + description ---
for d in plugins/se-harness-copilot/skills/*/; do
  s=$(basename "$d")
  check "skill $s: SKILL.md exists" test -f "$d/SKILL.md"
  check "skill $s: frontmatter description" test -n "$(get_field description "$d/SKILL.md")"
done

# --- commands: description frontmatter + matching command-skill with identical body ---
body() { awk 'BEGIN{n=0} /^---\r?$/{n++; next} n>=2{sub(/\r$/, ""); print}' "$1" | sed '/./,$!d'; }
for f in plugins/se-harness-copilot/commands/*.md; do
  c=$(basename "$f" .md)
  check "command $c: frontmatter description" test -n "$(get_field description "$f")"
  check "command $c: command-skill exists" test -f "plugins/se-harness-copilot/skills/$c/SKILL.md"
  check "command $c: command-skill body matches command"     bash -c "diff <(awk 'BEGIN{n=0} /^---\\r?\$/{n++; next} n>=2{sub(/\\r\$/, \"\"); print}' '$f' | sed '/./,\$!d') <(awk 'BEGIN{n=0} /^---\\r?\$/{n++; next} n>=2{sub(/\\r\$/, \"\"); print}' 'plugins/se-harness-copilot/skills/$c/SKILL.md' | sed '/./,\$!d')"
done


# --- scripts: bash syntax ---
for f in plugins/se-harness-copilot/scripts/*.sh tests/run-tests.sh; do
  check "bash -n: $f" bash -n "$f"
done

# --- scan-evidence.sh: shell count and AI SDK evidence ---
SE_FIX=$(mktemp -d 2>/dev/null || mktemp -d -t seharness)
SE_OUT="$SE_FIX.out"
printf '{"dependencies":{"openai":"1.0.0"}}\n' > "$SE_FIX/package.json"
printf '#!/usr/bin/env bash\n' > "$SE_FIX/one.sh"
bash plugins/se-harness-copilot/scripts/scan-evidence.sh "$SE_FIX" > "$SE_OUT" 2>&1
check "scan-evidence reports shell script count" grep -q "SHELL SCRIPTS count: 1" "$SE_OUT"
check "scan-evidence reports AI SDK dependency" grep -q '"openai"' "$SE_OUT"
rm -rf "$SE_FIX" "$SE_OUT"

# --- wiki-lint.sh: functional checks on fixture wikis ---
WL_FIX=$(mktemp -d 2>/dev/null || mktemp -d -t seharness)
WL_OUT="$WL_FIX.out"
printf '# Index\n\n- [payments](payments.md) — x\n- [ghost](ghost.md) — x\n' > "$WL_FIX/index.md"
printf '# Log\n' > "$WL_FIX/log.md"
printf '# Payments\n\nSee [[refunds]].\n\n## CONTRADICTION here\n\nsources: X, ingested 2026-07-15\n' > "$WL_FIX/payments.md"
i=0; while [ "$i" -lt 160 ]; do echo "filler $i" >> "$WL_FIX/payments.md"; i=$((i + 1)); done
printf '# Refunds\n' > "$WL_FIX/refunds.md"
printf '# Lonely\n\nsources: Y, ingested 2026-07-10\n' > "$WL_FIX/lonely.md"
printf '# Secrets\n\npassword = "hunter2-value"\n\nsources: Z, ingested 2026-07-12\n' > "$WL_FIX/secrets.md"
bash plugins/se-harness-copilot/scripts/wiki-lint.sh "$WL_FIX" > "$WL_OUT" 2>&1
WL_CODE=$?
check "wiki-lint exits 1 on findings" test "$WL_CODE" -eq 1
for tag in MISSING-FROM-INDEX DANGLING-INDEX-LINK ORPHAN NO-SOURCES CONTRADICTION OVERSIZE SECRET-HIT; do
  check "wiki-lint reports $tag" grep -q "$tag" "$WL_OUT"
done
check "wiki-lint never echoes secret content" bash -c "! grep -q hunter2 $WL_OUT"
WL_CLEAN=$(mktemp -d 2>/dev/null || mktemp -d -t seharness)
printf '# Index\n\n- [a](a.md) — x\n- [b](b.md) — x\n' > "$WL_CLEAN/index.md"
printf '# Log\n' > "$WL_CLEAN/log.md"
printf '# A\n\nSee [[b]].\n\nsources: X, ingested 2026-07-15\n' > "$WL_CLEAN/a.md"
printf '# B\n\nSee [[a]].\n\nsources: Y, ingested 2026-07-15\n' > "$WL_CLEAN/b.md"
bash plugins/se-harness-copilot/scripts/wiki-lint.sh "$WL_CLEAN" > "$WL_OUT" 2>&1
WL_CODE=$?
check "wiki-lint exits 0 when clean" test "$WL_CODE" -eq 0
check "wiki-lint reports clean" grep -q "wiki-lint: clean" "$WL_OUT"
check "wiki-lint exits 2 on missing dir" \
  bash -c 'bash plugins/se-harness-copilot/scripts/wiki-lint.sh "$0" >/dev/null 2>&1; test $? -eq 2' "$WL_FIX/nope"
rm -rf "$WL_FIX" "$WL_CLEAN" "$WL_OUT"

# --- workspace-validate.sh: additive schema (phase 1 of the workspace-orchestration plan) ---
WV_FIX=$(mktemp -d 2>/dev/null || mktemp -d -t seharness)

# today's shape (no schemaVersion key) must pass untouched — the backward-compatibility bar
cat > "$WV_FIX/today.yaml" <<'EOF'
workspace:
  name: acme
  topology: multi-repo
  units:
    - { name: frontend, repo: <url>/frontend.git, stack: [angular] }
contracts:
  - name: core-api
    file: docs/api/core-openapi.yaml
    provider: frontend
    consumers: []
EOF
check "workspace-validate: today's shape (no schemaVersion) exits 0" \
  bash plugins/se-harness-copilot/scripts/workspace-validate.sh "$WV_FIX/today.yaml"

# a well-formed additive manifest (schemaVersion + components + relationships) passes clean
cat > "$WV_FIX/good.yaml" <<'EOF'
schemaVersion: 2
workspace:
  name: acme
  units:
    - { name: frontend, repo: <url>/frontend.git, stack: [angular] }
    - { name: backend-core, repo: <url>/backend-core.git, stack: [dotnet] }
components:
  - id: storefront-ui
    kind: application
    boundary:
      type: repo
      path: frontend
    role: customer-ui
  - id: cart-api
    kind: service
    boundary:
      type: monorepo-package
      path: backend-core/services/cart-api
    role: backend-service
relationships:
  - from: storefront-ui
    to: cart-api
    type: calls
    evidence: contracts/cart-api.yaml
contracts:
  - name: cart-api
    file: contracts/cart-api.yaml
    provider: cart-api
    consumers: [storefront-ui]
EOF
check "workspace-validate: well-formed additive manifest exits 0" \
  bash plugins/se-harness-copilot/scripts/workspace-validate.sh "$WV_FIX/good.yaml"
WV_OUT="$WV_FIX.out"
bash plugins/se-harness-copilot/scripts/workspace-validate.sh "$WV_FIX/good.yaml" > "$WV_OUT" 2>&1
check "workspace-validate: well-formed additive manifest reports clean" grep -q "clean" "$WV_OUT"

# shared.methodology (phase 3) — checked regardless of schemaVersion
cat > "$WV_FIX/method-ok.yaml" <<'EOF'
workspace:
  name: acme
  shared:
    methodology: openspec
    org: {}
EOF
check "workspace-validate: valid shared.methodology, no schemaVersion, exits 0" \
  bash plugins/se-harness-copilot/scripts/workspace-validate.sh "$WV_FIX/method-ok.yaml"

cat > "$WV_FIX/method-bad.yaml" <<'EOF'
workspace:
  name: acme
  shared:
    methodology: scrum-of-scrums
EOF
bash plugins/se-harness-copilot/scripts/workspace-validate.sh "$WV_FIX/method-bad.yaml" > "$WV_OUT" 2>&1
WV_METHOD_CODE=$?
check "workspace-validate: invalid shared.methodology exits 2" test "$WV_METHOD_CODE" -eq 2
check "workspace-validate: invalid shared.methodology is reported" \
  grep -qF "shared.methodology 'scrum-of-scrums' is not one of" "$WV_OUT"

# violations: bad boundary.type, path outside any unit, missing evidence, unknown component id
cat > "$WV_FIX/bad.yaml" <<'EOF'
schemaVersion: 2
workspace:
  name: acme
  units:
    - { name: frontend, repo: <url>/frontend.git, stack: [angular] }
components:
  - id: ghost-service
    kind: service
    boundary:
      type: made-up-type
      path: nowhere/at/all
    role: backend-service
relationships:
  - from: ghost-service
    to: unknown-id
    type: not-a-real-type
EOF
bash plugins/se-harness-copilot/scripts/workspace-validate.sh "$WV_FIX/bad.yaml" > "$WV_OUT" 2>&1
WV_CODE=$?
check "workspace-validate: bad manifest exits 2" test "$WV_CODE" -eq 2
for msg in "not one of repo|monorepo-package|module" "does not resolve inside any declared unit" \
           "is not a declared component id" "missing evidence" "not a recognized relationship type"; do
  check "workspace-validate reports: $msg" grep -qF "$msg" "$WV_OUT"
done
check "workspace-validate: missing file exits 1" \
  bash -c 'bash plugins/se-harness-copilot/scripts/workspace-validate.sh "$0" >/dev/null 2>&1; test $? -eq 1' \
  "$WV_FIX/nope.yaml"
rm -rf "$WV_FIX" "$WV_OUT"

# --- contract-check.sh keeps working unchanged against a manifest with the additive keys ---
CC_SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/plugins/se-harness-copilot/scripts/contract-check.sh"
WVG=$(mktemp -d 2>/dev/null || mktemp -d -t seharness)
(
  cd "$WVG" && git init -q && git config user.email t@t.co && git config user.name t
  mkdir -p contracts
  cat > workspace.yaml <<'EOF'
schemaVersion: 2
workspace:
  name: acme
  units:
    - { name: frontend, repo: <url>/frontend.git, stack: [angular] }
    - { name: cart-api, repo: <url>/cart-api.git, stack: [dotnet] }
components:
  - id: storefront-ui
    kind: application
    boundary: { type: repo, path: frontend }
    role: customer-ui
relationships: []
contracts:
  - name: cart-api
    file: contracts/cart-api.yaml
    provider: cart-api
    consumers: [frontend]
EOF
  echo "v1" > contracts/cart-api.yaml
  git add -A && git commit -q -m base
) >/dev/null 2>&1
check "contract-check: additive manifest, no contract change, exits 0" \
  bash -c 'cd "$1" && bash "$0" HEAD' "$CC_SCRIPT" "$WVG"
(cd "$WVG" && echo "v2" > contracts/cart-api.yaml && git add -A) >/dev/null 2>&1
(cd "$WVG" && bash "$CC_SCRIPT" HEAD >/dev/null 2>&1); CC_CODE=$?
check "contract-check: additive manifest still flags a real contract change" test "$CC_CODE" -eq 2
rm -rf "$WVG"

# --- workspace-clone.sh: opt-in, confirmed, never-overwrite repo acquisition (phase 2) ---
WC_SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/plugins/se-harness-copilot/scripts/workspace-clone.sh"
WC_FIX=$(mktemp -d 2>/dev/null || mktemp -d -t seharness)
git init -q --bare "$WC_FIX/remote-a.git" >/dev/null 2>&1
mkdir -p "$WC_FIX/ws"
git clone -q "$WC_FIX/remote-a.git" "$WC_FIX/seed" >/dev/null 2>&1
STORED_URL=$(git -C "$WC_FIX/seed" remote get-url origin)
rm -rf "$WC_FIX/seed"
printf '# comment, then a blank line\n\nservice-a=%s\n' "$STORED_URL" > "$WC_FIX/repos.txt"

WC_OUT="$WC_FIX.out"
bash "$WC_SCRIPT" plan "$WC_FIX/repos.txt" "$WC_FIX/ws" > "$WC_OUT" 2>&1
check "workspace-clone: plan exits 0" test $? -eq 0
check "workspace-clone: plan reports missing before any clone" grep -q "service-a  *missing" "$WC_OUT"
check "workspace-clone: plan never touches disk" bash -c "[ ! -e '$WC_FIX/ws/service-a' ]"

bash "$WC_SCRIPT" apply "$WC_FIX/repos.txt" "$WC_FIX/ws" > "$WC_OUT" 2>&1
check "workspace-clone: apply (missing) exits 0" test $? -eq 0
check "workspace-clone: apply actually cloned the repo" test -d "$WC_FIX/ws/service-a/.git"

bash "$WC_SCRIPT" plan "$WC_FIX/repos.txt" "$WC_FIX/ws" > "$WC_OUT" 2>&1
check "workspace-clone: plan reports matches after clone" grep -q "service-a  *matches" "$WC_OUT"

bash "$WC_SCRIPT" apply "$WC_FIX/repos.txt" "$WC_FIX/ws" > "$WC_OUT" 2>&1
check "workspace-clone: re-apply on a matching clone exits 0 (no-op)" test $? -eq 0
check "workspace-clone: re-apply reports already-present, not a re-clone" grep -q "already present" "$WC_OUT"

mkdir -p "$WC_FIX/ws2/service-a" && echo unrelated > "$WC_FIX/ws2/service-a/file.txt"
bash "$WC_SCRIPT" apply "$WC_FIX/repos.txt" "$WC_FIX/ws2" > "$WC_OUT" 2>&1
WC_CODE=$?
check "workspace-clone: collision exits 2" test "$WC_CODE" -eq 2
check "workspace-clone: collision is reported, never touched" test -f "$WC_FIX/ws2/service-a/file.txt"
check "workspace-clone: collision content is untouched" grep -qF unrelated "$WC_FIX/ws2/service-a/file.txt"

check "workspace-clone: missing inventory file exits 1" \
  bash -c "bash '$WC_SCRIPT' plan '$WC_FIX/nope.txt' '$WC_FIX/ws' >/dev/null 2>&1; test \$? -eq 1"
rm -rf "$WC_FIX" "$WC_OUT"

# --- gate-check.sh: HITL gate + phase 5's workspace-plan.md row check ---
GC_SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/plugins/se-harness-copilot/scripts/gate-check.sh"
APPROVE_SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/plugins/se-harness-copilot/scripts/approve-requirement.sh"
APPROVAL_GUARD_SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/plugins/se-harness-copilot/scripts/approval-guard.sh"
GC_FIX=$(mktemp -d 2>/dev/null || mktemp -d -t seharness)
gc_payload() { printf '{"tool_name":"Bash","tool_input":{"command":"%s"}}' "$1"; }

(cd "$GC_FIX" && gc_payload "git push origin main" | bash "$GC_SCRIPT") >/dev/null 2>&1
check "gate-check: no .harness dir at all — allowed" test $? -eq 0

mkdir -p "$GC_FIX/.harness/requirements"
(cd "$GC_FIX" && gc_payload "git push origin main" | bash "$GC_SCRIPT") >/dev/null 2>&1
check "gate-check: harness dir, zero requirements — blocked" test $? -eq 2

(cd "$GC_FIX" && gc_payload "ls -la" | bash "$GC_SCRIPT") >/dev/null 2>&1
check "gate-check: non-irreversible command — always allowed" test $? -eq 0

cat > "$GC_FIX/.harness/requirements/REQ-001.md" <<'EOF'
---
id: REQ-001
status: draft
---
EOF
(cd "$GC_FIX" && gc_payload "git push origin main" | bash "$GC_SCRIPT") >/dev/null 2>&1
check "gate-check: REQ exists but draft — blocked" test $? -eq 2

sed -i 's/status: draft/status: approved/' "$GC_FIX/.harness/requirements/REQ-001.md" 2>/dev/null \
  || sed -i '' 's/status: draft/status: approved/' "$GC_FIX/.harness/requirements/REQ-001.md"
(cd "$GC_FIX" && gc_payload "git push origin main" | bash "$GC_SCRIPT") >/dev/null 2>&1
check "gate-check: approved status without a human record — blocked" test $? -eq 2
(cd "$GC_FIX" && bash "$APPROVE_SCRIPT" REQ-001 --yes --by test) >/dev/null 2>&1
check "approve-requirement: human approval record created" test -f "$GC_FIX/.harness/approvals/REQ-001.approval"
(cd "$GC_FIX" && gc_payload "git push origin main" | bash "$GC_SCRIPT") >/dev/null 2>&1
check "gate-check: valid human approval record, no workspace-plan.md — allowed" test $? -eq 0

(cd "$GC_FIX" && gc_payload "bash tools/harness/approve-requirement.sh REQ-001" | \
  bash "$APPROVAL_GUARD_SCRIPT") >/dev/null 2>&1
check "approval-guard: agent cannot invoke requirement approval" test $? -eq 2

mkdir -p "$GC_FIX/.harness/requirements/REQ-001"
cat > "$GC_FIX/.harness/requirements/REQ-001/workspace-plan.md" <<'EOF'
---
req: REQ-001
integration: passed
---
- component: frontend | status: pending | owner: implementer-frontend | outcome: UI done | depends_on: cart-api | evidence: -
- component: cart-api | status: done | owner: implementer-backend | outcome: API done | depends_on: - | evidence: -
EOF
GC_OUT="$GC_FIX.out"
(cd "$GC_FIX" && gc_payload "gh pr create --title x" | bash "$GC_SCRIPT") > "$GC_OUT" 2>&1
GC_CODE=$?
check "gate-check: approved REQ, a pending workspace-plan row — blocked" test "$GC_CODE" -eq 2
check "gate-check: blocked message names the pending component" grep -qF "frontend=pending" "$GC_OUT"
check "gate-check: blocked message leads with the actionable instruction" \
  bash -c "head -1 '$GC_OUT' | grep -qF 'must reach status: done'"

sed -i 's/status: pending/status: done/' "$GC_FIX/.harness/requirements/REQ-001/workspace-plan.md" 2>/dev/null \
  || sed -i '' 's/status: pending/status: done/' "$GC_FIX/.harness/requirements/REQ-001/workspace-plan.md"
(cd "$GC_FIX" && gc_payload "gh pr create --title x" | bash "$GC_SCRIPT") >/dev/null 2>&1
check "gate-check: all workspace-plan rows done — allowed" test $? -eq 0

# phase 7: many incomplete rows must still produce a short, actionable message — the Copilot
# hook adapter truncates a deny reason to 500 chars, so the instruction can't depend on a row
# dump that might get cut off first.
for i in 1 2 3 4 5 6 7 8; do
  echo "- component: svc$i | status: pending | owner: x | outcome: x | depends_on: - | evidence: -" \
    >> "$GC_FIX/.harness/requirements/REQ-001/workspace-plan.md"
done
(cd "$GC_FIX" && gc_payload "git push" | bash "$GC_SCRIPT") > "$GC_OUT" 2>&1
check "gate-check: many incomplete rows still exits 2" test $? -eq 2
check "gate-check: many incomplete rows reports the true total count" grep -qF "(8 total)" "$GC_OUT"
check "gate-check: many incomplete rows message stays well under 500 chars" \
  bash -c "[ \$(wc -c < '$GC_OUT') -lt 500 ]"

# phase 8: all rows done is not enough — the combined integration check must also have passed
rm -rf "$GC_FIX/.harness/requirements/REQ-001" "$GC_FIX/.harness/requirements/REQ-001.md"
mkdir -p "$GC_FIX/.harness/requirements/REQ-002"
cat > "$GC_FIX/.harness/requirements/REQ-002.md" <<'EOF'
---
id: REQ-002
status: approved
---
EOF
(cd "$GC_FIX" && bash "$APPROVE_SCRIPT" REQ-002 --yes --by test) >/dev/null 2>&1
check "approve-requirement: second human approval record created" test -f "$GC_FIX/.harness/approvals/REQ-002.approval"
cat > "$GC_FIX/.harness/requirements/REQ-002/workspace-plan.md" <<'EOF'
---
req: REQ-002
integration: pending
---
- component: frontend | status: done | owner: a | outcome: x | depends_on: - | evidence: -
- component: cart-api | status: done | owner: b | outcome: x | depends_on: - | evidence: -
EOF
(cd "$GC_FIX" && gc_payload "git push" | bash "$GC_SCRIPT") > "$GC_OUT" 2>&1
check "gate-check: all rows done but integration: pending — blocked" test $? -eq 2
check "gate-check: integration-pending message cites §5.4" grep -qF "does not mean the pieces work together" "$GC_OUT"

sed -i 's/integration: pending/integration: failed/' "$GC_FIX/.harness/requirements/REQ-002/workspace-plan.md" 2>/dev/null \
  || sed -i '' 's/integration: pending/integration: failed/' "$GC_FIX/.harness/requirements/REQ-002/workspace-plan.md"
(cd "$GC_FIX" && gc_payload "git push" | bash "$GC_SCRIPT") >/dev/null 2>&1
check "gate-check: integration: failed — blocked" test $? -eq 2

sed -i 's/integration: failed/integration: passed/' "$GC_FIX/.harness/requirements/REQ-002/workspace-plan.md" 2>/dev/null \
  || sed -i '' 's/integration: failed/integration: passed/' "$GC_FIX/.harness/requirements/REQ-002/workspace-plan.md"
(cd "$GC_FIX" && gc_payload "git push" | bash "$GC_SCRIPT") >/dev/null 2>&1
check "gate-check: integration: passed, all rows done — allowed" test $? -eq 0

# a workspace-plan.md with no integration: field at all (pre-phase-8 shape) defaults to not
# passed, never to an implicit pass
cat > "$GC_FIX/.harness/requirements/REQ-002/workspace-plan.md" <<'EOF'
- component: frontend | status: done | owner: a | outcome: x | depends_on: - | evidence: -
EOF
(cd "$GC_FIX" && gc_payload "git push" | bash "$GC_SCRIPT") >/dev/null 2>&1
check "gate-check: missing integration: field defaults to blocked, not an implicit pass" test $? -eq 2
rm -rf "$GC_FIX" "$GC_OUT"

# --- run-state.sh: durable goal runs can resume and close ---
RS_SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/plugins/se-harness-copilot/scripts/run-state.sh"
RS_FIX=$(mktemp -d 2>/dev/null || mktemp -d -t seharness)
mkdir -p "$RS_FIX/.harness"
RS_ID=$(cd "$RS_FIX" && bash "$RS_SCRIPT" start "test resumable run")
check "run-state: start returns a RUN id" grep -q '^RUN-' <<< "$RS_ID"
(cd "$RS_FIX" && bash "$RS_SCRIPT" phase preflight started)
(cd "$RS_FIX" && bash "$RS_SCRIPT" bind REQ-101)
(cd "$RS_FIX" && bash "$RS_SCRIPT" phase preflight "done")
RS_OUT=$(cd "$RS_FIX" && bash "$RS_SCRIPT" resume 2>&1)
check "run-state: resume reports the active run" grep -qF "$RS_ID" <<< "$RS_OUT"
check "run-state: resume names the next phase" grep -qF "next:  grill" <<< "$RS_OUT"
(cd "$RS_FIX" && bash "$RS_SCRIPT" close "done")
(cd "$RS_FIX" && bash "$RS_SCRIPT" resume >/dev/null 2>&1)
check "run-state: closed run is no longer resumable" test $? -eq 1
rm -rf "$RS_FIX"

# --- workspace-scan-evidence.sh: §10, full workspace-root scan collector ---
WSE_SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/plugins/se-harness-copilot/scripts/workspace-scan-evidence.sh"
WSE_FIX=$(mktemp -d 2>/dev/null || mktemp -d -t seharness)
WSE_OUT="$WSE_FIX.out"

# mono-repo: path: form with a NESTED path — must resolve to the nested dir, not <name>
cat > "$WSE_FIX/workspace.yaml" <<'EOF'
workspace:
  name: acme
  units:
    - name: example-service
      path: services/example
      stack: []
EOF
mkdir -p "$WSE_FIX/services/example/.harness"
echo 'project: {}' > "$WSE_FIX/services/example/.harness/profile.yaml"
echo '{"name":"example"}' > "$WSE_FIX/services/example/package.json"
bash "$WSE_SCRIPT" "$WSE_FIX" > "$WSE_OUT" 2>&1
check "workspace-scan-evidence: mono-repo exits 0" test $? -eq 0
check "workspace-scan-evidence: resolves nested path:, not just the unit name" \
  grep -qF "UNIT: example-service ($WSE_FIX/services/example)" "$WSE_OUT"
check "workspace-scan-evidence: scans the bootstrapped unit's real manifest" grep -qF '"name":"example"' "$WSE_OUT"

# multi-repo: repo: form (flow style), mixed readiness — one scanned, one not-bootstrapped,
# one not-cloned at all
cat > "$WSE_FIX/workspace.yaml" <<'EOF'
workspace:
  name: acme
  units:
    - { name: frontend, repo: <url>/frontend.git, stack: [angular] }
    - { name: backend-core, repo: <url>/backend-core.git, stack: [dotnet] }
    - { name: not-cloned, repo: <url>/not-cloned.git, stack: [] }
EOF
mkdir -p "$WSE_FIX/frontend/.harness" "$WSE_FIX/backend-core"
echo 'project: {}' > "$WSE_FIX/frontend/.harness/profile.yaml"
bash "$WSE_SCRIPT" "$WSE_FIX" > "$WSE_OUT" 2>&1
check "workspace-scan-evidence: multi-repo exits 0" test $? -eq 0
check "workspace-scan-evidence: reports NOT-BOOTSTRAPPED for a cloned-but-uninitialized unit" \
  grep -qF "NOT-BOOTSTRAPPED" "$WSE_OUT"
check "workspace-scan-evidence: reports NOT-CLONED for a missing unit" grep -qF "NOT-CLONED" "$WSE_OUT"
check "workspace-scan-evidence: summary counts scanned/skipped correctly" \
  grep -qF "scanned: 1, skipped: 2" "$WSE_OUT"

# undeclared directory: already bootstrapped but not in workspace.yaml — must be proposed,
# never silently adopted; node_modules-style noise must never be flagged
mkdir -p "$WSE_FIX/mystery-service/.harness" "$WSE_FIX/node_modules"
echo 'project: {}' > "$WSE_FIX/mystery-service/.harness/profile.yaml"
bash "$WSE_SCRIPT" "$WSE_FIX" > "$WSE_OUT" 2>&1
check "workspace-scan-evidence: flags an undeclared bootstrapped directory" grep -qF "UNDECLARED" "$WSE_OUT"
check "workspace-scan-evidence: never flags node_modules as undeclared" \
  bash -c "! grep -q 'UNDECLARED.*node_modules' '$WSE_OUT'"
rm -rf "$WSE_FIX/mystery-service" "$WSE_FIX/node_modules"

# no workspace.yaml and no repos.txt — usage error, not a silent "nothing to do"
EMPTY_FIX=$(mktemp -d 2>/dev/null || mktemp -d -t seharness)
bash "$WSE_SCRIPT" "$EMPTY_FIX" >/dev/null 2>&1
check "workspace-scan-evidence: no manifest at all exits 1" test $? -eq 1
rm -rf "$EMPTY_FIX" "$WSE_FIX" "$WSE_OUT"

# --- v1.5 Copilot approval, memory, eval, and script regressions ---
PORT_SCRIPTS="$(pwd)/plugins/se-harness-copilot/scripts"

IC_FIX=$(mktemp -d 2>/dev/null || mktemp -d -t seharness)
mkdir -p "$IC_FIX/.harness/requirements" "$IC_FIX/.harness/memory"
cat > "$IC_FIX/.harness/requirements/REQ-001.md" <<'EOF'
---
id: REQ-001
status: in-progress
---
body marker active
status: done
EOF
touch -t 202001010000 "$IC_FIX/.harness/requirements/REQ-001.md"
cat > "$IC_FIX/.harness/requirements/REQ-002.md" <<'EOF'
---
id: REQ-002
status: epic
---
body marker epic
EOF
IC_OUT=$(cd "$IC_FIX" && bash "$PORT_SCRIPTS/inject-context.sh")
check "inject-context reads status from frontmatter, not the REQ body" \
  bash -c "printf '%s' '$IC_OUT' | grep -q 'body marker active' && ! printf '%s' '$IC_OUT' | grep -q 'body marker epic'"
rm -rf "$IC_FIX"

MIG_FIX=$(mktemp -d 2>/dev/null || mktemp -d -t seharness)
mkdir -p "$MIG_FIX/.harness"
printf '{"version":"1.0"}\n' > "$MIG_FIX/.harness/agentstack.lock"
bash "$PORT_SCRIPTS/migrate.sh" "$MIG_FIX" > "$MIG_FIX/out" 2>&1
check "migrate records a baseline schema without a migration chain" \
  "$PY" -c "import json,sys; assert json.load(open(sys.argv[1]))['schema_version'] == 1" "$MIG_FIX/.harness/agentstack.lock"
check "migrate does not use GNU-only sed 0,/ address" \
  bash -c "! grep -Fq '0,/{/' plugins/se-harness-copilot/scripts/migrate.sh"
rm -rf "$MIG_FIX"

EXP_FIX=$(mktemp -d 2>/dev/null || mktemp -d -t seharness)
mkdir -p "$EXP_FIX/.github/agents"
printf 'stale\n' > "$EXP_FIX/.github/agents/architect.md"
bash "$PORT_SCRIPTS/export-agents.sh" copilot "$EXP_FIX" >/dev/null 2>&1
check "export-agents regenerates named agent profiles" \
  bash -c "test -s '$EXP_FIX/.github/agents/architect.md' && ! grep -q '^stale$' '$EXP_FIX/.github/agents/architect.md'"
check "export-agents strips the .agent source suffix when cleaning exports" \
  grep -Fq '${b%.agent}' plugins/se-harness-copilot/scripts/export-agents.sh
rm -rf "$EXP_FIX"

check "new-project profile defaults gate scope to strict" \
  grep -qE '^[[:space:]]+scope: strict' plugins/se-harness-copilot/templates/profile.yaml
check "goal uses structural-memory status, impact, and refresh operations" \
  bash -c "grep -Fq 'status' plugins/se-harness-copilot/commands/harness-goal.md && grep -Fq 'impact' plugins/se-harness-copilot/commands/harness-goal.md && grep -Fq 'refresh' plugins/se-harness-copilot/commands/harness-goal.md && ! grep -q '/harness-mem-graphify' plugins/se-harness-copilot/commands/harness-goal.md"
check "goal directs AI features to REQ-tagged eval cases" \
  bash -c "grep -q 'AI features' plugins/se-harness-copilot/commands/harness-goal.md && grep -q 'harness-eval add-case' plugins/se-harness-copilot/commands/harness-goal.md && grep -q 'should_not' plugins/se-harness-copilot/commands/harness-goal.md"
check "architect receives structural-memory operations from the supervisor" \
  bash -c "grep -q 'Do not assume skill access' plugins/se-harness-copilot/agents/architect.agent.md && grep -q 'the relevant' plugins/se-harness-copilot/commands/harness-goal.md && grep -q 'delegation message' plugins/se-harness-copilot/commands/harness-goal.md"
check "bootstrap report includes fallback and rubric approval next steps" \
  bash -c "grep -q 'pending-manual / fallback / declined' plugins/se-harness-copilot/commands/harness-bootstrap.md && grep -q 'approve-eval-change.sh rubric' plugins/se-harness-copilot/commands/harness-bootstrap.md"
check "init reports AI eval setup and Copilot version stamp location" \
  bash -c "grep -q 'AI evals' plugins/se-harness-copilot/commands/harness-init.md && grep -q 'tools/harness/plugin.json' plugins/se-harness-copilot/commands/harness-init.md"
check "sync detects missing and stale vendored plugin assets" \
  bash -c "grep -q 'templates/profile.yaml' plugins/se-harness-copilot/commands/harness-sync.md && grep -q 'tools/harness/plugin.json' plugins/se-harness-copilot/commands/harness-sync.md && grep -q 'status' plugins/se-harness-copilot/commands/harness-sync.md"
check "scan uses structural-memory operations without per-driver instructions" \
  bash -c "grep -q 'status' plugins/se-harness-copilot/commands/harness-scan.md && grep -q 'query' plugins/se-harness-copilot/commands/harness-scan.md && grep -q 'refresh' plugins/se-harness-copilot/commands/harness-scan.md && ! grep -q 'graphify-out/graph.json' plugins/se-harness-copilot/commands/harness-scan.md"
check "bootstrap skill description includes evals and shell lint" \
  bash -c "grep -q 'AI evals, and shell lint' plugins/se-harness-copilot/skills/harness-bootstrap/SKILL.md && grep -q 'methodology, evals' plugins/se-harness-copilot/skills/harness-bootstrap/SKILL.md"

GATE_FIX=$(mktemp -d 2>/dev/null || mktemp -d -t seharness)
mkdir -p "$GATE_FIX/.harness/requirements"
cp plugins/se-harness-copilot/templates/profile.yaml "$GATE_FIX/.harness/profile.yaml"
(
  cd "$GATE_FIX" && git init -q -b main && git config user.name Tester && git config user.email t@example.com
  cat > .harness/requirements/REQ-001.md <<'EOF'
---
id: REQ-001
status: approved
---
## Refined requirement
Test gate scope.

## Acceptance criteria
- [ ] scoped approval

## Out of scope
- none
EOF
  git add -A && git commit -qm "seed"
  bash "$PORT_SCRIPTS/approve-requirement.sh" REQ-001 --yes --by test >/dev/null
)
GATE_PAYLOAD='{"tool_name":"Bash","tool_input":{"command":"git push origin main"}}'
(
  cd "$GATE_FIX" && git checkout -qb feat/REQ-001-scoped
  printf '%s' "$GATE_PAYLOAD" | bash "$PORT_SCRIPTS/gate-check.sh" >/dev/null 2>&1
)
GATE_CODE=$?
check "gate scope: matching REQ branch is unlocked by its approval" test "$GATE_CODE" -eq 0
(
  cd "$GATE_FIX" && git checkout -qb feat/REQ-002-other main
  printf '%s' "$GATE_PAYLOAD" | bash "$PORT_SCRIPTS/gate-check.sh" >/dev/null 2>&1
)
GATE_CODE=$?
check "gate scope: another REQ branch is not unlocked by REQ-001 approval" test "$GATE_CODE" -eq 2
(
  cd "$GATE_FIX" && git checkout -q main && printf 'project: {}\n' > .harness/profile.yaml
  printf '%s' "$GATE_PAYLOAD" | bash "$PORT_SCRIPTS/gate-check.sh" >/dev/null 2>&1
)
GATE_CODE=$?
check "gate scope: absent scope preserves legacy lenient behavior" test "$GATE_CODE" -eq 0
(
  cd "$GATE_FIX" || exit
  sed -i.bak 's/scoped approval/scoped approval changed/' .harness/requirements/REQ-001.md 2>/dev/null \
    || sed -i '' 's/scoped approval/scoped approval changed/' .harness/requirements/REQ-001.md
  rm -f .harness/requirements/REQ-001.md.bak
  bash "$PORT_SCRIPTS/approve-requirement.sh" status REQ-001
) > "$GATE_FIX/status" 2>&1
check "approve-requirement reports stale approval after criteria change" \
  grep -q 'REQ-001.*stale' "$GATE_FIX/status"
rm -rf "$GATE_FIX"

HI_FIX=$(mktemp -d 2>/dev/null || mktemp -d -t seharness)
mkdir -p "$HI_FIX/.harness"
HI_OUT=$(printf '%s' '{"toolName":"bash","toolArgs":"{\"command\":\"git push origin main\"}"}' | \
  bash -c ". '$PORT_SCRIPTS/hook-input.sh'; hook_read_input; hook_parse V=command; printf '%s' \"\$V\"")
check "hook-input parses Copilot CLI toolArgs" test "$HI_OUT" = "git push origin main"
HI_CODE=0
(
  cd "$HI_FIX"
  printf '%s' '{"tool_name":"Bash","tool_input":{"command":"bash tools/harness/approve-requirement.sh REQ-001 --yes"}}' | \
    bash "$PORT_SCRIPTS/approval-guard.sh" >/dev/null 2>&1
) || HI_CODE=$?
check "approval-guard blocks agent-run requirement approval" test "$HI_CODE" -eq 2
check "irreversible command classifier blocks push but allows status" \
  bash -c ". '$PORT_SCRIPTS/irreversible-cmd.sh'; is_irreversible 'git push origin main' && ! is_irreversible 'git status'"
rm -rf "$HI_FIX"

LS_FIX=$(mktemp -d 2>/dev/null || mktemp -d -t seharness)
mkdir -p "$LS_FIX/bin" "$LS_FIX/project/.harness"
printf '#!/usr/bin/env bash\necho ok\n' > "$LS_FIX/project/good.sh"
env PATH="$LS_FIX/bin:/usr/bin:/bin" LINT_SHELL_SHELLCHECK= bash "$PORT_SCRIPTS/lint-shell.sh" \
  --root "$LS_FIX/project" > "$LS_FIX/out" 2>&1
LS_CODE=$?
check "lint-shell uses a recorded bash -n fallback when ShellCheck is unavailable" \
  bash -c "test '$LS_CODE' -eq 0 && grep -q 'syntax-only check' '$LS_FIX/out' && grep -q 'bash -n' '$LS_FIX/project/.harness/state/lint-shell.json'"
printf '#!/usr/bin/env bash\nif then\n' > "$LS_FIX/project/bad.sh"
env PATH="$LS_FIX/bin:/usr/bin:/bin" LINT_SHELL_SHELLCHECK= bash "$PORT_SCRIPTS/lint-shell.sh" \
  --root "$LS_FIX/project" > "$LS_FIX/out" 2>&1
LS_CODE=$?
check "lint-shell fallback still catches syntax errors" test "$LS_CODE" -eq 1
check "eval layer-1 CI job is wired and gates the badge" \
  bash -c "grep -q 'evals-layer1:' .github/workflows/ci.yml && grep -q 'evals-layer1' .github/workflows/ci.yml"
rm -rf "$LS_FIX"

ICHECK_FIX=$(mktemp -d 2>/dev/null || mktemp -d -t seharness)
mkdir -p "$ICHECK_FIX/bin"
printf '#!/bin/sh\necho Darwin\n' > "$ICHECK_FIX/bin/uname"
printf '#!/bin/sh\nexit 0\n' > "$ICHECK_FIX/bin/brew"
chmod +x "$ICHECK_FIX/bin/uname" "$ICHECK_FIX/bin/brew"
env PATH="$ICHECK_FIX/bin:/usr/bin:/bin" LINT_SHELL_SHELLCHECK= \
  bash "$PORT_SCRIPTS/install-shellcheck.sh" --dry-run > "$ICHECK_FIX/out" 2>&1
ICHECK_CODE=$?
check "install-shellcheck dry-run never installs and explains syntax-only fallback" \
  bash -c "test '$ICHECK_CODE' -eq 4 && grep -q 'would run: brew install shellcheck' '$ICHECK_FIX/out' && grep -q 'syntax-only check' '$ICHECK_FIX/out'"
rm -rf "$ICHECK_FIX"

RB_FIX=$(mktemp -d 2>/dev/null || mktemp -d -t seharness)
printf 'generated one\n' > "$RB_FIX/one"
printf 'generated two\n' > "$RB_FIX/two"
bash "$PORT_SCRIPTS/render-block.sh" "$RB_FIX/target.md" "$RB_FIX/one" >/dev/null
RB_STATUS=$(bash "$PORT_SCRIPTS/render-block.sh" --check "$RB_FIX/target.md")
check "render-block marks a fresh generated block clean" test "$RB_STATUS" = clean
sed 's/generated one/hand edit/' "$RB_FIX/target.md" > "$RB_FIX/edited"
mv "$RB_FIX/edited" "$RB_FIX/target.md"
bash "$PORT_SCRIPTS/render-block.sh" "$RB_FIX/target.md" "$RB_FIX/two" >/dev/null 2>&1
RB_CODE=$?
check "render-block refuses to overwrite a hand-edited block" test "$RB_CODE" -eq 3
check "render-block preserves edits and writes a proposed block" \
  bash -c "grep -q 'hand edit' '$RB_FIX/target.md' && grep -q 'generated two' '$RB_FIX/target.md.seaa.proposed'"
rm -rf "$RB_FIX"

DR_FIX=$(mktemp -d 2>/dev/null || mktemp -d -t seharness)
mkdir -p "$DR_FIX/.harness"
cat > "$DR_FIX/.harness/profile.yaml" <<'EOF'
observability:
  status: configured
  provider: langfuse
  host: https://trace.example.test
  decided: 2026-01-02
methodology: openspec
EOF
printf 'LANGFUSE_PUBLIC_KEY=public-sentinel\nLANGFUSE_SECRET_KEY=secret-sentinel\n' > "$DR_FIX/.env.harness"
(cd "$DR_FIX" && bash "$PORT_SCRIPTS/decision-review.sh") > "$DR_FIX/out" 2>&1
check "decision-review reports configured choices without printing secrets" \
  bash -c "grep -q 'observability[[:space:]]configured[[:space:]]langfuse @ https://trace.example.test' '$DR_FIX/out' && grep -q 'methodology[[:space:]]configured[[:space:]]openspec' '$DR_FIX/out' && ! grep -q 'sentinel' '$DR_FIX/out'"
rm -rf "$DR_FIX"

DX_FIX=$(mktemp -d 2>/dev/null || mktemp -d -t seharness)
mkdir -p "$DX_FIX/docs"
printf 'readable note\n' > "$DX_FIX/docs/note.md"
printf 'image bytes\n' > "$DX_FIX/docs/photo.png"
printf 'opaque\n' > "$DX_FIX/docs/archive.unknownext"
printf 'junk\n' > "$DX_FIX/docs/~\$temporary.tmp"
bash "$PORT_SCRIPTS/doc-extract.sh" --inventory "$DX_FIX/docs" "$DX_FIX/missing" > "$DX_FIX/inventory"
check "doc-extract inventories supported, image, unsupported, junk, and missing paths" \
  bash -c "grep -q 'FORMAT[[:space:]]md[[:space:]]1.*ready' '$DX_FIX/inventory' && grep -q 'FORMAT[[:space:]]png[[:space:]]1.*flagged-ocr' '$DX_FIX/inventory' && grep -q 'FORMAT[[:space:]]unknownext[[:space:]]1.*unsupported' '$DX_FIX/inventory' && grep -q 'JUNK[[:space:]]1' '$DX_FIX/inventory' && grep -q 'MISSING_PATH' '$DX_FIX/inventory'"
bash "$PORT_SCRIPTS/doc-extract.sh" --extract "$DX_FIX/docs/photo.png" > "$DX_FIX/out" 2>&1
DX_CODE=$?
check "doc-extract refuses OCR-flagged images" test "$DX_CODE" -eq 7
rm -rf "$DX_FIX"

OT_FIX=$(mktemp -d 2>/dev/null || mktemp -d -t seharness)
(
  cd "$OT_FIX" || exit
  env LANGFUSE_PUBLIC_KEY= LANGFUSE_SECRET_KEY= bash "$PORT_SCRIPTS/langfuse-otel-env.sh" > out 2>err
)
OT_CODE=$?
check "OTel helper fails closed with no exports when credentials are missing" \
  bash -c "test '$OT_CODE' -eq 1 && test ! -s '$OT_FIX/out' && grep -q 'missing.*LANGFUSE_PUBLIC_KEY.*LANGFUSE_SECRET_KEY' '$OT_FIX/err'"
(
  cd "$OT_FIX" || exit
  env LANGFUSE_PUBLIC_KEY=public LANGFUSE_SECRET_KEY=secret \
    bash "$PORT_SCRIPTS/langfuse-otel-env.sh" --host https://trace.example.test/ --capture-content > exports 2>err
)
check "OTel helper exports the configured endpoint and opt-in content capture" \
  bash -c "grep -q 'https://trace.example.test/api/public/otel' '$OT_FIX/exports' && grep -q 'OTEL_INSTRUMENTATION_GENAI_CAPTURE_MESSAGE_CONTENT=true' '$OT_FIX/exports'"
rm -rf "$OT_FIX"

MEM_FIX=$(mktemp -d 2>/dev/null || mktemp -d -t seharness)
mkdir -p "$MEM_FIX/.harness/memory"
printf 'tracked memory dir\n' > "$MEM_FIX/.harness/memory/README.md"
(
  cd "$MEM_FIX" || exit
  git init -q -b main && git config user.name Tester && git config user.email t@example.com
  git add -A && git commit -qm seed
  printf '%s' '{"tool_name":"Bash","tool_input":{"command":"echo '\"'\"'git commit'\"'\"'"}}' | \
    bash "$PORT_SCRIPTS/memory-log-commit.sh"
)
check "memlog ignores text that only mentions git commit" \
  bash -c "test ! -d '$MEM_FIX/.harness/memory/daily'"
(
  cd "$MEM_FIX" || exit
  printf 'committed change\n' > committed.txt && git add committed.txt && git commit -qm 'actual commit subject'
  printf '%s' '{"tool_name":"Bash","tool_input":{"command":"git commit -m pretend"}}' | \
    bash "$PORT_SCRIPTS/memory-log-commit.sh"
)
check "memlog records the actual fresh commit subject" \
  bash -c "grep -R -q 'actual commit subject' '$MEM_FIX/.harness/memory/daily'"
rm -rf "$MEM_FIX"

check "registry advertises shell lint and project AI evals" \
  "$PY" -c "import json; d=json.load(open('plugins/se-harness-copilot/registry/recommendations.json')); assert d['lint']['shell']['tool']=='shellcheck'; assert d['lint']['shell']['install_script']=='scripts/install-shellcheck.sh'; assert 'eval-run.sh' in d['evals']['note']"

check "evalkit and project-eval datasets are parsed by the layer-1 runner" \
  "$PY" -c "import json,pathlib; p=pathlib.Path('evals/datasets'); assert len([json.loads(x) for x in (p/'l1_evalkit.jsonl').read_text().splitlines() if x and not x.startswith('#')]) == 10; assert len([json.loads(x) for x in (p/'l1_project_evals.jsonl').read_text().splitlines() if x and not x.startswith('#')]) == 28"
check "evalkit rubrics and self-tests are present" \
  bash -c "test -s evals/lib/evalkit_tests.py && test -s evals/rubrics/architect.v1.json && test -s evals/rubrics/reviewer.v1.json && test -s evals/rubrics/story_writer.v1.json"
check "agent prompt files contain LF only" \
  "$PY" -c "from pathlib import Path; fs=Path('plugins/se-harness-copilot/agents').glob('*.md'); assert all(b'\\r' not in p.read_bytes() for p in fs)"

# --- v1.6.0: demo-loan-app trial fixes (ported from se-harness), Copilot paths ---
SX="$(pwd)/plugins/se-harness-copilot/scripts"
C=plugins/se-harness-copilot/commands
# EGM (se-harness v1.5.1) is Claude Code only: never offered here, but shared manifests stay valid
MV_FIX=$(mktemp -d 2>/dev/null || mktemp -d -t seharness)
for m in se-harness openspec spec-kit bmad egm; do
  printf 'workspace:\n  name: acme\n  shared:\n    methodology: %s\n' "$m" > "$MV_FIX/method-$m.yaml"
  check "workspace-validate: shared.methodology '$m' is accepted" \
    bash plugins/se-harness-copilot/scripts/workspace-validate.sh "$MV_FIX/method-$m.yaml"
done
rm -rf "$MV_FIX"
check "registry: egm is listed as unsupported and unavailable on Copilot" \
  "$PY" -c "
import json
m = json.load(open('plugins/se-harness-copilot/registry/recommendations.json', encoding='utf-8'))['methodologies']
e = m['egm']
assert e['kind'] == 'unsupported' and e['available'] is False and 'marketplace' not in e and 'plugin' not in e"
check "egm: no /harness-methodology-egm command or skill ships" \
  bash -c "test ! -e $C/harness-methodology-egm.md && test ! -e plugins/se-harness-copilot/skills/harness-methodology-egm"
check "egm: init and bootstrap never offer EGM as a methodology choice" \
  bash -c "grep -q 'EGM.*is never offered here' $C/harness-init.md && grep -q 'EGM is never offered' $C/harness-bootstrap.md && ! grep -q 'harness-methodology-egm' $C/*.md"
check "egm: goal falls back to the built-in loop with a one-line notice, no EGM skills" \
  bash -c "f=$C/harness-goal.md; grep -q 'Methodology is EGM' \$f && grep -q \"EGM doesn't support Copilot CLI\" \$f && ! grep -q 'egm-draft\|egm-review\|egm-drift-report' \$f"
check "no plugin command mentions Claude Code plugin install paths" \
  bash -c "! grep -rn 'claude plugin \|\.claude/plugins\|CLAUDE_PLUGIN_ROOT\|CLAUDE_PROJECT_DIR' $C plugins/se-harness-copilot/skills"
# init: memory question, workspace .env.harness, workspace approvals dir, launcher
check "init: structural-memory question fits four options (four drivers, defer through Other)" \
  bash -c "f=$C/harness-init.md; grep -q 'Fit the question in four options' \$f"
check "init: workspace setup creates the workspace-root .env.harness" \
  bash -c "f=$C/harness-init.md; grep -q 'Workspace-root \`.env.harness\`' \$f && grep -q 'env.harness.workspace.example\` to \`.env.harness\` at the' \$f"
check "init: workspace root gets requirements/, approvals/ and the launcher" \
  bash -c "grep -q 'approvals/.gitkeep. there' $C/harness-init.md && grep -q 'tools/harness/se-harness.sh' $C/harness-init.md"
check "init/bootstrap: no AI feature means scaffold only, no judge/CI/secret" \
  bash -c "grep -q 'no AI feature found, recommend \"not yet\"' $C/harness-init.md && grep -q 'No AI feature yet' $C/harness-bootstrap.md"
# mem-graphify: app-only graphs, post-commit hook, no accidental LLM calls
check "mem-graphify: managed .graphifyignore block keeps harness files out, never a whole tools/" \
  bash -c "f=$C/harness-mem-graphify.md; grep -q '# >>> se-harness (managed by /harness-mem-graphify' \$f && grep -qx '   tools/harness/' \$f && grep -qx '   .harness/' \$f && ! grep -qx '   tools/' \$f && ! grep -qx '   .claude/' \$f"
check "mem-graphify: the update hook is a git post-commit hook, Copilot postToolUse only as fallback" \
  bash -c "f=$C/harness-mem-graphify.md; grep -q '## Post-commit update hook' \$f && grep -q 'install-graphify-git-hook.sh' \$f && grep -q 'Agent fallback (only if the user declines the git hook)' \$f && grep -q 'copilot-hook-adapter.sh post tools/harness/graphify-update-hook.sh' \$f"
check "graphify runs with GRAPHIFY_BACKEND=none unless the user opted into LLM labels" \
  bash -c "grep -q 'GRAPHIFY_BACKEND=none' $C/harness-mem-graphify.md && grep -q 'GRAPHIFY_BACKEND=none graphify update' $SX/graphify-update-hook.sh && grep -q 'llm_labels: false' plugins/se-harness-copilot/templates/profile.yaml"
GH_FIX=$(mktemp -d 2>/dev/null || mktemp -d -t seharness)
GH_HOOK="$SX/graphify-update-hook.sh"
mkdir -p "$GH_FIX/bin" "$GH_FIX/repo"
printf '#!/usr/bin/env bash\necho "${PWD##*/} $*" >> "%s/calls.log"\n' "$GH_FIX" > "$GH_FIX/bin/graphify"; chmod +x "$GH_FIX/bin/graphify"
( cd "$GH_FIX/repo" && git init -q && git config user.email t@t && git config user.name t && git config core.autocrlf false \
  && printf 'workspace:\n  units:\n    - name: a\n      path: app-a\n    - name: b\n      path: "app-b/"   # c\ncomponents:\n  - id: x\n    boundary:\n      path: app-c\n' > workspace.yaml \
  && for u in app-a app-b app-c; do mkdir -p $u/.harness $u/graphify-out; printf 'memory:\n  structural_driver: graphify\n' > $u/.harness/profile.yaml; echo '{}' > $u/graphify-out/graph.json; echo x > $u/f.ts; done \
  && git add -A && git commit -qm init && echo y >> app-b/f.ts && echo y >> app-c/f.ts && git commit -qam b ) >/dev/null 2>&1
gh_run() { # <dir> <command>: run the hook there (Copilot CLI payload) with the fake graphify
  rm -f "$GH_FIX/calls.log"
  ( cd "$1" && printf '{"toolName":"bash","toolArgs":"{\\"command\\":\\"%s\\"}"}' "$2" | PATH="$GH_FIX/bin:$PATH" bash "$GH_HOOK" )
  for _ in 1 2 3 4 5 6 7 8 9 10; do [ -s "$GH_FIX/calls.log" ] && break; sleep 0.3; done
  cat "$GH_FIX/calls.log" 2>/dev/null
}
GH_R_ROOT=$(gh_run "$GH_FIX/repo" 'git commit -m x')
GH_R_UNIT=$(gh_run "$GH_FIX/repo/app-a" 'git commit -m x')
GH_R_ECHO=$(gh_run "$GH_FIX/repo" 'echo git commit')
check "graphify hook at a mono-repo root refreshes only the touched units listed in units[].path" test "$GH_R_ROOT" = 'app-b update . --no-cluster'
check "graphify hook inside a unit still refreshes that unit" test "$GH_R_UNIT" = 'app-a update . --no-cluster'
check "graphify hook ignores a command that only mentions git commit" test -z "$GH_R_ECHO"
GH_INST="$SX/install-graphify-git-hook.sh"
GH_NOVENDOR=$(cd "$GH_FIX/repo" && bash "$GH_INST" >/dev/null 2>&1; echo $?)
mkdir -p "$GH_FIX/repo/tools/harness" && cp "$SX/graphify-update-hook.sh" "$SX/hook-input.sh" "$SX/irreversible-cmd.sh" "$GH_FIX/repo/tools/harness/"
GH_INST1=$(cd "$GH_FIX/repo" && bash "$GH_INST")
GH_INST2=$(cd "$GH_FIX/repo" && bash "$GH_INST")
rm -f "$GH_FIX/calls.log"
( cd "$GH_FIX/repo" && echo z >> app-a/f.ts && PATH="$GH_FIX/bin:$PATH" git commit -qam user-commit ) >/dev/null 2>&1
for _ in 1 2 3 4 5 6 7 8 9 10; do [ -s "$GH_FIX/calls.log" ] && break; sleep 0.3; done
GH_R_GIT=$(cat "$GH_FIX/calls.log" 2>/dev/null)
GH_R_AGENT=$(gh_run "$GH_FIX/repo" 'git commit -m x')
check "graphify git hook installer refuses until graphify-update-hook.sh is vendored" test "$GH_NOVENDOR" = 1
check "graphify git hook installer installs once and is idempotent" bash -c "case '$GH_INST1' in installed:*) ;; *) exit 1;; esac; case '$GH_INST2' in 'already installed'*) ;; *) exit 1;; esac"
check "graphify git hook refreshes the touched unit on a plain terminal commit" test "$GH_R_GIT" = 'app-a update . --no-cluster'
check "graphify agent hook stands down when the git hook is installed (no double run)" test -z "$GH_R_AGENT"
rm -rf "$GH_FIX"
GI=$(mktemp -d 2>/dev/null || mktemp -d -t seharness)
( cd "$GI" && git init -q && mkdir -p tools/harness && cp "$GH_HOOK" tools/harness/ \
  && printf '#!/bin/bash\necho mine\nexit 0\n' > .git/hooks/post-commit && cp .git/hooks/post-commit "$GI/orig" ) >/dev/null 2>&1
GI_ADD=$(cd "$GI" && bash "$GH_INST" >/dev/null 2>&1; sed -n '1p;5,$p' .git/hooks/post-commit)
GI_DEL=$(cd "$GI" && bash "$GH_INST" --uninstall >/dev/null 2>&1; cmp -s .git/hooks/post-commit "$GI/orig" && echo same)
GI_PY=$(cd "$GI" && printf '#!/usr/bin/env python3\nprint(1)\n' > .git/hooks/post-commit && bash "$GH_INST" >/dev/null 2>&1; echo "$? $(grep -c 'se-harness' .git/hooks/post-commit)")
check "graphify git hook installer keeps the user's own hook, block right after the shebang" test "$GI_ADD" = "$(printf '#!/bin/bash\necho mine\nexit 0')"
check "graphify git hook --uninstall gives back the user's hook byte for byte" test "$GI_DEL" = same
check "graphify git hook installer leaves a non-shell hook alone (exit 2)" test "$GI_PY" = '2 0'
rm -rf "$GI"
GUF=$(mktemp -d 2>/dev/null || mktemp -d -t seharness)
mkdir -p "$GUF/bin" "$GUF/u/.harness" "$GUF/u/graphify-out"
printf '#!/usr/bin/env bash\ntouch "%s/called"\n' "$GUF" > "$GUF/bin/graphify"; chmod +x "$GUF/bin/graphify"
printf 'memory:\n  structural_driver: codegraph\n  graphify:\n    llm_labels: false\n' > "$GUF/u/.harness/profile.yaml"; echo '{}' > "$GUF/u/graphify-out/graph.json"
( cd "$GUF/u" && PATH="$GUF/bin:$PATH" bash "$SX/graphify-update-hook.sh" --git-post-commit ) >/dev/null 2>&1; sleep 1
check "graphify hook reads structural_driver exactly (a graphify: key alone doesn't count)" test ! -e "$GUF/called"
rm -rf "$GUF"
# contract-check: an approved REQ's "## Contract changes" lets exactly those contracts through
CCF=$(mktemp -d 2>/dev/null || mktemp -d -t seharness)
( cd "$CCF" && git init -q && git config user.email t@t && git config user.name t && git config core.autocrlf false \
  && printf 'contracts:\n  - name: loan-api\n    file: api/openapi.yaml\n    provider: a\n    consumers: [b]\n  - name: other\n    file: api/other.yaml\n    provider: x\n    consumers: [y]\n' > workspace.yaml \
  && mkdir -p api .harness/requirements .harness/approvals && echo a > api/openapi.yaml && echo a > api/other.yaml && git add -A && git commit -qm init \
  && printf -- '---\nid: REQ-002\nstatus: draft\n---\n# REQ-002\n## Refined requirement\nx\n## Acceptance criteria\n- [ ] y\n## Out of scope\n- z\n## Contract changes\n- loan-api (api/openapi.yaml)\n' > .harness/requirements/REQ-002.md \
  && git checkout -qb feat/REQ-002-x && bash "$SX/approve-requirement.sh" REQ-002 --yes && echo b >> api/openapi.yaml && git commit -qam "REQ-002 x" ) >/dev/null 2>&1
CC_DECL=$(cd "$CCF" && bash "$SX/contract-check.sh" HEAD~1 >/dev/null 2>&1; echo $?)
CC_UNDECL=$(cd "$CCF" && echo b >> api/other.yaml && git commit -qam more >/dev/null 2>&1; bash "$SX/contract-check.sh" HEAD~2 >/dev/null 2>&1; echo $?)
check "contract-check: a contract the approved REQ declares under Contract changes passes" test "$CC_DECL" = 0
check "contract-check: an undeclared contract change still blocks" test "$CC_UNDECL" = 2
rm -rf "$CCF"
# approval-guard: redirects to /dev/null aren't writes; real writes still blocked; launcher shown
AGF=$(mktemp -d 2>/dev/null || mktemp -d -t seharness); mkdir -p "$AGF/.harness/approvals" "$AGF/.harness/requirements"
ag() { ( cd "$AGF" && printf '{"tool_name":"Bash","tool_input":{"command":"%s"}}' "$1" | bash "$SX/approval-guard.sh" >/dev/null 2>&1 ); echo $?; }
check "guard: a read-only look with 2>/dev/null is allowed" test "$(ag 'ls .harness/approvals 2>/dev/null')" = 0
check "guard: a write with 2>/dev/null in it is still blocked" test "$(ag 'echo x 2>/dev/null > .harness/approvals/f')" = 2
mkdir -p "$AGF/tools/harness" && cp "$SX/se-harness.sh" "$AGF/tools/harness/"
AG_MSG=$(cd "$AGF" && printf '{"tool_name":"Bash","tool_input":{"command":"bash x/approve-requirement.sh REQ-1"}}' | bash "$SX/approval-guard.sh" 2>&1 >/dev/null)
check "guard: the approve command it shows is the stable launcher, not the versioned cache path" bash -c "printf '%s' \"\$1\" | grep -q 'bash tools/harness/se-harness.sh approve-requirement <REQ-ID>'" _ "$AG_MSG"
check "guard: the agent can't run approve-requirement through the launcher" test "$(ag 'bash tools/harness/se-harness.sh approve-requirement REQ-1')" = 2
rm -rf "$AGF"
check "se-harness.sh launcher runs the sibling script and rejects odd names" bash -c "cd '$SX' && bash se-harness.sh approve-requirement status >/dev/null 2>&1; [ \$? -ne 127 ] && ! bash se-harness.sh 'x;rm' >/dev/null 2>&1"
LXF=$(mktemp -d 2>/dev/null || mktemp -d -t seharness)
mkdir -p "$LXF/.copilot/p/se-harness-copilot/1.5.0/scripts" "$LXF/.copilot/p/se-harness-copilot/1.6.0/scripts" "$LXF/proj/tools/harness"
for v in 1.5.0 1.6.0; do printf '{"version": "%s"}\n' "$v" > "$LXF/.copilot/p/se-harness-copilot/$v/plugin.json"; printf 'echo "ran %s $*"\n' "$v" > "$LXF/.copilot/p/se-harness-copilot/$v/scripts/approve-requirement.sh"; done
cp "$SX/se-harness.sh" "$LXF/proj/tools/harness/"
LX_OUT=$(cd "$LXF/proj" && HOME="$LXF" bash tools/harness/se-harness.sh approve-requirement REQ-1 2>&1)
check "se-harness.sh falls back to the newest installed se-harness-copilot plugin" test "$LX_OUT" = 'ran 1.6.0 REQ-1'
rm -rf "$LXF"
# harness-check: Copilot hooks at a parent (mono-repo root) count for a unit
HCF=$(mktemp -d 2>/dev/null || mktemp -d -t seharness)
( cd "$HCF" && git init -q && mkdir -p .github/hooks app/.harness/requirements && echo '{"version":1,"hooks":{}}' > .github/hooks/se-harness.json && echo '<!-- se-harness -->' > app/AGENTS.md ) >/dev/null 2>&1
HC_OUT=$(cd "$HCF/app" && HOME="$HCF/nouser" bash "$SX/eval-run.sh" harness-check 2>&1)
check "harness-check: Copilot hooks at the mono-repo root count for a unit" bash -c "printf '%s' \"\$1\" | grep -q 'PASS hooks:'" _ "$HC_OUT"
rm -rf "$HCF"
# doc-extract --images: embedded pictures out of a .docx
DXF=$(mktemp -d 2>/dev/null || mktemp -d -t seharness)
"$PY" -c "import zipfile,sys; z=zipfile.ZipFile(sys.argv[1],'w'); z.writestr('word/document.xml','<w/>'); z.writestr('word/media/image1.png','x'); z.writestr('word/media/image2.emf','x'); z.close()" "$DXF/t.docx" 2>/dev/null
DX_OUT=$(bash "$SX/doc-extract.sh" --images "$DXF/t.docx" -o "$DXF/out" 2>/dev/null | sed 's#.*/##')
check "doc-extract --images unpacks a .docx's viewable pictures (skips emf)" test "$DX_OUT" = image1.png
rm -rf "$DXF"
# command docs
check "question rules (four options, no None in multiSelect) in init/bootstrap/scan/conventions" \
  bash -c "for f in harness-init harness-bootstrap harness-scan harness-conventions; do grep -q '^## How to ask' $C/\$f.md && grep -q 'No \"None\" option in a multiSelect' $C/\$f.md || exit 1; done"
check "scan/conventions/bootstrap take --unit <name>, matched exactly" \
  bash -c "for f in harness-scan harness-conventions harness-bootstrap; do grep -q '^argument-hint:.*--unit <name>' $C/\$f.md && grep -q 'Never fuzzy-match' $C/\$f.md || exit 1; done"
check "cloud: oci is an allowed value (profile, init, registry)" \
  bash -c "grep -q 'oci' plugins/se-harness-copilot/templates/profile.yaml && grep -q 'gcp / oci' $C/harness-init.md && grep -q '\"oci\"' plugins/se-harness-copilot/registry/recommendations.json"
check "no plugin file shows a --config form carrying a Langfuse key" \
  bash -c "! grep -rn -- '--config LANGFUSE_SECRET_KEY\|--config LANGFUSE_PUBLIC_KEY' plugins/se-harness-copilot docs"
check "bootstrap: port check before a localhost host; Prettier/line-ending blocks; MCP env credentials" \
  bash -c "f=$C/harness-bootstrap.md; grep -q 'Port check before offering a localhost host' \$f && grep -q '.prettierignore' \$f && grep -q 'text eol=lf' \$f && grep -q 'GITHUB_PERSONAL_ACCESS_TOKEN' \$f && ! grep -qx '   CLAUDE.md' \$f"
check "wiki: MCP-loaded check, bare ATLASSIAN_BASE_URL, pictures, transcript glossary" \
  bash -c "f=$C/harness-mem-wiki.md; grep -q 'Are the MCP tools loaded in this session' \$f && grep -q 'is the bare site URL' \$f && grep -q 'doc-extract.sh --images' \$f && grep -q 'Domain terms get misheard' \$f"
check "goal: tracker/branch preflight, story transitions, test issue type, approval and memory commits" \
  bash -c "f=$C/harness-goal.md; grep -q '### 0c. Tracker and branch readiness' \$f && grep -q 'Keep the story.s status moving' \$f && grep -q 'Test cases need a test issue type' \$f && grep -q 'Then commit the approval yourself' \$f && grep -q 'chore(memory): REQ-NNN session' \$f && grep -q 'close it as' \$f"
check "AGENTS.md template: offer /harness-goal, never stash/switch unasked, scratch data" \
  bash -c "grep -q 'never build new work on another REQ' plugins/se-harness-copilot/templates/AGENTS.md.tmpl && grep -q 'scratch copy of any local data' plugins/se-harness-copilot/templates/AGENTS.md.tmpl"

# --- v1.7.0: trial-2 findings (fresh 1.6.0 install in demo-loan-app) ---
T2=$(mktemp -d 2>/dev/null || mktemp -d -t seharness)
# approval-guard reads code, not text: quoted words, commit messages and heredoc bodies don't trigger it
mkdir -p "$T2/g/.harness/approvals" "$T2/g/.harness/requirements"
agj() { ( cd "$T2/g" && "$PY" -c 'import json,sys; print(json.dumps({"tool_name":"Bash","tool_input":{"command":sys.argv[1]}}))' "$1" \
  | bash "$SX/approval-guard.sh" >/dev/null 2>&1 ); echo $?; }
check "guard: a commit message with <email> (a '>' in quotes) is allowed" \
  test "$(agj 'git commit -m "feat: x

Co-Authored-By: Bot <noreply@example.com>"')" = 0
check "guard: a heredoc body that only mentions approve-eval-change is allowed" \
  test "$(agj "$(printf 'cat > notes.md <<EOF\nrun approve-eval-change.sh later\nEOF')")" = 0
check "guard: grep for the script name is allowed" test "$(agj 'grep -rn approve-requirement.sh docs/')" = 0
check "guard: approve-requirement status is allowed" test "$(agj 'bash tools/harness/approve-requirement.sh status')" = 0
check "guard: running it through a variable is blocked" \
  test "$(agj 'S=tools/harness/approve-requirement.sh; bash $S REQ-1 --yes')" = 2
check "guard: approve-eval-change run directly is blocked" test "$(agj 'bash x/approve-eval-change.sh feat')" = 2
check "guard: a python heredoc writing an approval is blocked" \
  test "$(agj "$(printf "python - <<EOF\nopen('.harness/approvals/REQ-1.approval','w').write('x')\nEOF")")" = 2
check "guard: a redirect into .harness/approvals is still blocked" test "$(agj 'echo x > ".harness/approvals/f"')" = 2

# run-state: the log needs evidence; gate3 can be not-applicable with a reason
mkdir -p "$T2/r/.harness" && ( cd "$T2/r" && git init -q && bash "$SX/run-state.sh" start "t" ) >/dev/null 2>&1
rs() { ( cd "$T2/r" && bash "$SX/run-state.sh" "$@" >/dev/null 2>&1 ); echo $?; }
check "run-state: done without started is refused" test "$(rs phase grill "done")" != 0
check "run-state: skipped without a note is refused" test "$(rs phase triage skipped)" != 0
rs phase refine started >/dev/null
check "run-state: done for an evidence phase without --evidence is refused" test "$(rs phase refine "done")" != 0
check "run-state: --evidence that doesn't exist is refused" test "$(rs phase refine "done" --evidence nope.md)" != 0
echo x > "$T2/r/REQ-001.md"
check "run-state: done with real evidence is accepted" test "$(rs phase refine "done" --evidence REQ-001.md)" = 0
check "run-state: gate3 not-applicable needs a reason" test "$(rs gate gate3 not-applicable)" != 0
check "run-state: gate1 can't be not-applicable" test "$(rs gate gate1 not-applicable why)" != 0
check "run-state: gate3 not-applicable with a reason is accepted" test "$(rs gate gate3 not-applicable 'library, nothing deploys')" = 0
check "run-state: summary shows the evidence and the n/a reason" \
  bash -c "cd '$T2/r' && out=\$(bash '$SX/run-state.sh' show) && printf '%s' \"\$out\" | grep -q 'REQ-001.md' && printf '%s' \"\$out\" | grep -q 'because'"

# contract-check: globs, shared-data, CRLF manifest, and a warning when relationships have no contracts
mkdir -p "$T2/c" && ( cd "$T2/c" && git init -q && git config user.email t@t && git config user.name t && git config core.autocrlf false \
  && mkdir -p api data && echo a > api/v1.yaml && echo '[]' > data/loans.json \
  && printf 'contracts:\r\n  - name: api   # the loan API\r\n    file: "api/*.yaml"\r\n    provider: a\r\n    consumers: [b]\r\n  - name: loans-store\r\n    kind: shared-data\r\n    file: data/loans.json\r\n    provider: a\r\n    consumers: [b]\r\n' > workspace.yaml \
  && git add -A && git commit -qm init ) >/dev/null 2>&1
CC_GLOB=$(cd "$T2/c" && echo b >> api/v1.yaml && git commit -qam g >/dev/null 2>&1; bash "$SX/contract-check.sh" HEAD~1 >/dev/null 2>&1; echo $?)
CC_DATA=$(cd "$T2/c" && echo '[1]' > data/loans.json && git commit -qam d >/dev/null 2>&1; bash "$SX/contract-check.sh" HEAD~1 >/dev/null 2>&1; echo $?)
check "contract-check: a glob contract on a CRLF manifest with comments catches a change" test "$CC_GLOB" = 2
check "contract-check: a shared-data contract catches a change to the data file" test "$CC_DATA" = 2
mkdir -p "$T2/w" && ( cd "$T2/w" && git init -q && git config user.email t@t && git config user.name t \
  && printf 'contracts: []\nrelationships:\n  - from: a\n    to: b\n    type: calls\n' > workspace.yaml && echo x > f && git add -A && git commit -qm i && echo y >> f && git commit -qam j ) >/dev/null 2>&1
CC_WARN=$(cd "$T2/w" && bash "$SX/contract-check.sh" HEAD~1 2>&1 >/dev/null; echo "rc=$?")
check "contract-check: relationships with no contracts warn and don't block" \
  bash -c "printf '%s' \"\$1\" | grep -q 'no contracts' && printf '%s' \"\$1\" | grep -q 'rc=0'" _ "$CC_WARN"

# yaml-flat: the one YAML reader; errors name file:line
printf 'a:\n  b: "x # y"   # c\n  l: [p, q]\n  m:\n    - { name: n, stack: [s] }\n' > "$T2/ok.yaml"
check "yaml-flat: quotes, comments, inline lists and list-of-map items" \
  bash -c "out=\$(bash '$SX/yaml-flat.sh' '$T2/ok.yaml') && printf '%s\n' \"\$out\" | grep -qx 'a.b	x # y' && printf '%s\n' \"\$out\" | grep -qx 'a.l\[2\]	q' && printf '%s\n' \"\$out\" | grep -qx 'a.m\[1\].name	n'"
printf 'a:\n  b: 1\n  b: 2\n' > "$T2/dup.yaml"
check "yaml-flat: a duplicate key is an error with file:line" \
  bash -c "! bash '$SX/yaml-flat.sh' --check '$T2/dup.yaml' 2>'$T2/e' && grep -q 'dup.yaml:3' '$T2/e'"
printf 'a:\n\tb: 1\n' > "$T2/tab.yaml"
check "yaml-flat: a tab indent is an error" bash -c "! bash '$SX/yaml-flat.sh' --check '$T2/tab.yaml' 2>/dev/null"
check "yaml-flat: the shipped profile and workspace templates parse" \
  bash -c "bash '$SX/yaml-flat.sh' --check plugins/se-harness-copilot/templates/profile.yaml && bash '$SX/yaml-flat.sh' --check plugins/se-harness-copilot/templates/workspace.yaml"

# render-template: AGENTS.md renders from the profile with no tag left over
RT_OUT=$(bash "$SX/render-template.sh" --set project.name=demo plugins/se-harness-copilot/templates/AGENTS.md.tmpl plugins/se-harness-copilot/templates/profile.yaml 2>/dev/null)
check "render-template: AGENTS.md renders with no {{ left" bash -c "[ -n \"\$1\" ] && ! printf '%s' \"\$1\" | grep -q '{{'" _ "$RT_OUT"
check "render-template: no guardrails section when guardrails is empty" bash -c "! printf '%s' \"\$1\" | grep -q '^## Guardrails'" _ "$RT_OUT"
sed 's/^  guardrails: \[\].*/  guardrails: [no prod data, no PII in logs]/' plugins/se-harness-copilot/templates/profile.yaml > "$T2/prof-g.yaml"
check "render-template: the guardrails heading appears once, with each rule" \
  bash -c "out=\$(bash '$SX/render-template.sh' plugins/se-harness-copilot/templates/AGENTS.md.tmpl '$T2/prof-g.yaml') && [ \"\$(printf '%s\n' \"\$out\" | grep -c '^## Guardrails')\" = 1 ] && printf '%s' \"\$out\" | grep -q -- '- no PII in logs'"
check "render-template: --inner leaves out the START/END markers" \
  bash -c "! bash '$SX/render-template.sh' --inner plugins/se-harness-copilot/templates/AGENTS.md.tmpl plugins/se-harness-copilot/templates/profile.yaml | grep -q 'SEAA:GENERATED'"
printf '# {{project.nmae}}\n' > "$T2/typo.tmpl"
check "render-template: an unknown tag is an error" bash -c "! bash '$SX/render-template.sh' '$T2/typo.tmpl' plugins/se-harness-copilot/templates/profile.yaml 2>/dev/null"

# workspace-validate: inline comments in a CRLF manifest, and --profile
printf 'units:   # the repos\r\n  - name: web   # front end\r\n    path: web\r\n' > "$T2/ws.yaml"
check "workspace-validate: a CRLF manifest with inline comments is clean" bash "$SX/workspace-validate.sh" "$T2/ws.yaml"
check "workspace-validate --profile: the shipped profile template passes (with a name)" \
  bash -c "sed 's/^  name: \"\"/  name: demo/' plugins/se-harness-copilot/templates/profile.yaml > '$T2/p.yaml' && bash '$SX/workspace-validate.sh' --profile '$T2/p.yaml'"
sed 's/^  scope: .*/  scope: loose/' "$T2/p.yaml" > "$T2/p-bad.yaml"
check "workspace-validate --profile: a bad enum value fails" bash -c "! bash '$SX/workspace-validate.sh' --profile '$T2/p-bad.yaml' >/dev/null 2>&1"

# graphify hook at a mono-repo root: refreshes touched units, then merges the workspace graph
mkdir -p "$T2/m/bin" "$T2/m/graphify-out"
printf '#!/usr/bin/env bash\necho "$*" >> "%s/calls"\ncase "$1" in merge-graphs) for a; do [ "$p" = --out ] && echo "{}" > "$a"; p=$a; done ;; esac\n' "$T2/m" > "$T2/m/bin/graphify"; chmod +x "$T2/m/bin/graphify"
( cd "$T2/m" && git init -q && git config user.email t@t && git config user.name t \
  && printf 'units:\n  - name: a\n    path: a\n  - name: b\n    path: b\n' > workspace.yaml && echo '{"old":1}' > graphify-out/graph.json \
  && for u in a b; do mkdir -p $u/.harness $u/graphify-out && printf 'memory:\n  structural_driver: graphify\n' > $u/.harness/profile.yaml && echo '{}' > $u/graphify-out/graph.json && echo x > $u/f; done \
  && git add -A && git commit -qm i && echo y >> a/f && git commit -qam j \
  && PATH="$T2/m/bin:$PATH" bash "$SX/graphify-update-hook.sh" --git-post-commit ) >/dev/null 2>&1
for _ in 1 2 3 4 5 6 7 8 9 10; do grep -q merge-graphs "$T2/m/calls" 2>/dev/null && break; sleep 1; done; sleep 1
check "graphify hook: a mono-repo commit refreshes the unit it touched" grep -q update "$T2/m/calls"
check "graphify hook: then the workspace graph is merged and replaced" \
  bash -c "grep -q merge-graphs '$T2/m/calls' && ! grep -q old '$T2/m/graphify-out/graph.json'"

# doc-extract / transcribe: tool report and usage errors
check "doc-extract --check-tools lists pdftoppm, pdfinfo and faster-whisper" \
  bash -c "out=\$(bash '$SX/doc-extract.sh' --check-tools 2>/dev/null); for t in pdftoppm pdfinfo faster-whisper; do printf '%s' \"\$out\" | grep -q \"TOOL	\$t\" || exit 1; done"
bash "$SX/transcribe.sh" >/dev/null 2>&1; check "transcribe: no arguments is a usage error (exit 1)" test $? -eq 1
bash "$SX/transcribe.sh" "$T2/none.mp4" "$T2/o.txt" >/dev/null 2>&1; check "transcribe: a missing media file exits 1" test $? -eq 1
bash "$SX/transcribe.sh" --probe >/dev/null 2>&1; TR_RC=$?
check "transcribe --probe exits 0 (found) or 3 (not found)" bash -c "[ $TR_RC = 0 ] || [ $TR_RC = 3 ]"

# eval scaffold leaves the CI workflow out (it is its own opt-in)
( cd "$T2" && mkdir s && cd s && bash "$SX/eval-run.sh" scaffold ) >/dev/null 2>&1
check "eval scaffold: creates evals/ but not evals/ci/" bash -c "test -f '$T2/s/evals/eval.config.json' && test ! -e '$T2/s/evals/ci'"
rm -rf "$T2"

# docs for the trial-2 fixes
check "goal: evidence table, size-S direct path, verify recipe, gate3 n/a, close after merge" \
  bash -c "f=$C/harness-goal.md; grep -q -- '--evidence' \$f && grep -q 'verify.command' \$f && grep -q 'not-applicable' \$f && grep -q 'close REQ-NNN' \$f"
check "init/scan/bootstrap/conventions: option descriptions say what each choice does" \
  bash -c "for f in harness-init harness-bootstrap harness-scan harness-conventions; do grep -q 'so the user can choose from the question alone' $C/\$f.md || exit 1; done"
check "init/scan: guardrail violations become scratchpad items" \
  bash -c "grep -q 'Needs fixing' $C/harness-scan.md && grep -q 'SCRATCHPAD.md' $C/harness-scan.md && grep -q 'Needs fixing' $C/harness-init.md"
check "commands render AGENTS.md with render-template.sh" \
  bash -c "for f in harness-init harness-scan harness-sync harness-bootstrap harness-conventions; do grep -q 'render-template.sh' $C/\$f.md || exit 1; done"
check "wiki: --check-tools, partial PDFs recorded, transcribe.sh" \
  bash -c "f=$C/harness-mem-wiki.md; grep -q 'check-tools' \$f && grep -q 'pages_total' \$f && grep -q 'transcribe.sh' \$f"
check "profile template has a verify: recipe" grep -q '^verify:' plugins/se-harness-copilot/templates/profile.yaml
check "copilot: render-template docs, graphify installer notes and gitignore name no Claude files" \
  bash -c "! grep -n 'CLAUDE.md\|\.claude/' $C/harness-init.md $C/harness-scan.md $C/harness-sync.md $C/harness-bootstrap.md $C/harness-conventions.md $C/harness-mem-graphify.md plugins/se-harness-copilot/templates/gitignore.harness"
check "copilot: init reports plugin state from copilot plugin list" \
  bash -c "grep -q 'Plugin state, reported once' $C/harness-init.md && grep -q 'copilot plugin list' $C/harness-init.md && ! grep -q 'claude plugin' $C/harness-init.md"

# --- privacy invariant: plugins make no network calls (see PRIVACY.md) ---
check "no network calls in plugin scripts" \
  bash -c "! grep -rlE 'curl |wget |Invoke-WebRequest|Invoke-RestMethod' plugins/*/scripts/"

# --- open-source hygiene: files exist and license ships with each plugin ---
for f in LICENSE plugins/se-harness-copilot/LICENSE \
         PRIVACY.md CONTRIBUTING.md CODE_OF_CONDUCT.md README.md; do
  check "file exists: $f" test -s "$f"
done
check "hooks.json (copilot) declares version 1" \
  "$PY" -c "import json; assert json.load(open('plugins/se-harness-copilot/hooks.json'))['version'] == 1"

echo "-----------------------------------------"
echo "$PASS passing, $FAIL failing"
[ -n "${TESTS_COUNT_FILE:-}" ] && echo "$PASS" > "$TESTS_COUNT_FILE"
[ "$FAIL" -eq 0 ]
