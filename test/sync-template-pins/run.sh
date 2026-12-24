#!/usr/bin/env bash
# Runs scripts/sync-template-pins.mjs against a fixture Dependabot branch in a scratch repository:
# - bumping shared actions (checkout, alls-green, codeql-action/init+analyze+upload-sarif) updates templates/ci.yml and
#   templates/scorecard.yml (including subpath upload-sarif and version comments) and leaves scorecard-action and
#   <release-sha> placeholders untouched.
# - applying the returned base64 additions makes the exact pin check of ci.yml pass, and a second run produces no
#   changes (idempotent).
# - conflicting SHAs for the same action across .github/workflows fail non-zero.
set -euo pipefail

root=$(cd "$(dirname "$0")/../.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# Extract the "Templates pin the SHAs of .github/workflows" step from ci.yml so this test verifies the real gate.
awk '
  /^ +- name: Templates pin the SHAs of \.github\/workflows$/ { step = 1; next }
  step && !body && /^ +run: \|$/ { body = 1; next }
  body {
    if ($0 == "") { print; next }
    match($0, /^ */)
    if (!indent) indent = RLENGTH
    if (RLENGTH < indent) exit
    print substr($0, indent + 1)
  }' "$root/.github/workflows/ci.yml" > "$work/check-pins.sh"
grep -q 'pins\[repo\]' "$work/check-pins.sh" || { echo "pin check step not found in ci.yml"; exit 1; }

make_repo() {
  rm -rf "$work/repo"
  mkdir -p "$work/repo/.github/workflows" "$work/repo/templates"
  cp "$root"/.github/workflows/*.yml "$work/repo/.github/workflows/"
  cp "$root"/templates/*.yml "$work/repo/templates/"
  cd "$work/repo"
  git init -q -b main
  git config user.name test
  git config user.email test@example.invalid
  git config commit.gpgsign false
  git add -A
  git commit -qm 'chore: baseline'
}

# 1. Fixture Dependabot branch bumping checkout, alls-green and codeql-action in .github/workflows only.
make_repo
git checkout -qb dependabot/github_actions/actions-fixture
new_checkout='aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa'
new_alls_green='bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb'
new_codeql='cccccccccccccccccccccccccccccccccccccccc'

node -e '
  const fs = require("node:fs");
  const replacements = [
    [/actions\/checkout@[0-9a-f]{40} # v[^\n]+/g, `actions/checkout@${process.argv[1]} # v7.9.0`],
    [/re-actors\/alls-green@[0-9a-f]{40} # v[^\n]+/g, `re-actors/alls-green@${process.argv[2]} # v1.9.0`],
    [/github\/codeql-action\/(init|analyze|upload-sarif)@[0-9a-f]{40} # v[^\n]+/g, `github/codeql-action/$1@${process.argv[3]} # v4.99.0`],
  ];
  for (const name of fs.readdirSync(".github/workflows").filter((f) => f.endsWith(".yml"))) {
    const file = `.github/workflows/${name}`;
    let text = fs.readFileSync(file, "utf8");
    for (const [pat, rep] of replacements) text = text.replace(pat, rep);
    fs.writeFileSync(file, text, "utf8");
  }
' "$new_checkout" "$new_alls_green" "$new_codeql"

git add -A
git commit -qm 'chore(deps): bump actions in workflows'
pr_head=$(git rev-parse HEAD)

# Before sync, the real ci.yml pin check must fail on the fixture branch.
if bash "$work/check-pins.sh" > /dev/null 2>&1; then
  echo "FAIL: ci.yml pin check unexpectedly passed before sync"
  exit 1
fi

# Switch back to main (just as pull_request_target checks out main and never checks out the PR).
git checkout -q main
node "$root/scripts/sync-template-pins.mjs" "$pr_head" > "$work/additions.json"

# Must update exactly templates/ci.yml and templates/scorecard.yml.
paths=$(jq -r '.[].path' "$work/additions.json" | sort | tr '\n' ' ')
if [ "$paths" != "templates/ci.yml templates/scorecard.yml " ]; then
  echo "FAIL: unexpected updated paths: $paths"
  exit 1
fi

# Apply the base64 additions onto the fixture Dependabot branch as createCommitOnBranch would.
git checkout -q dependabot/github_actions/actions-fixture
node -e '
  const fs = require("node:fs");
  for (const { path, contents } of JSON.parse(fs.readFileSync(process.argv[1], "utf8"))) {
    fs.writeFileSync(path, Buffer.from(contents, "base64"));
  }
' "$work/additions.json"

# Verify expected lines and untouched lines.
grep -qF "re-actors/alls-green@${new_alls_green} # v1.9.0" templates/ci.yml
grep -qF "LandinHaus/workflows/.github/workflows/gates.yml@<release-sha> # <version>" templates/ci.yml
grep -qF "actions/checkout@${new_checkout} # v7.9.0" templates/scorecard.yml
grep -qF "github/codeql-action/upload-sarif@${new_codeql} # v4.99.0" templates/scorecard.yml
grep -qF "ossf/scorecard-action@" templates/scorecard.yml
# scorecard-action must be unchanged from main.
diff <(git show main:templates/scorecard.yml | grep 'ossf/scorecard-action@') <(grep 'ossf/scorecard-action@' templates/scorecard.yml)

# After sync, the real ci.yml pin check must pass.
bash "$work/check-pins.sh"

# Commit and verify a second run is idempotent (empty JSON array).
git add -A
git commit -qm 'chore(templates): sync action pins with workflows'
synced_head=$(git rev-parse HEAD)
again=$(node "$root/scripts/sync-template-pins.mjs" "$synced_head")
if [ "$again" != "[]" ]; then
  echo "FAIL: second run was not idempotent: $again"
  exit 1
fi
echo "ok   shared action bumps sync templates and pass ci.yml pin check"

# 2. Conflicting SHAs for the same action in .github/workflows must fail non-zero.
make_repo
node -e '
  const fs = require("node:fs");
  const text = fs.readFileSync(".github/workflows/codeql.yml", "utf8")
    .replace(/actions\/checkout@[0-9a-f]{40}/, "actions/checkout@dddddddddddddddddddddddddddddddddddddddd");
  fs.writeFileSync(".github/workflows/codeql.yml", text, "utf8");
'
git add -A
git commit -qm 'chore: introduce conflicting checkout SHA'
conflict_head=$(git rev-parse HEAD)
if node "$root/scripts/sync-template-pins.mjs" "$conflict_head" > /dev/null 2>"$work/conflict.err"; then
  echo "FAIL: conflicting SHAs did not fail"
  exit 1
fi
grep -qF 'conflicting SHAs' "$work/conflict.err"
echo "ok   conflicting SHAs in .github/workflows fail loudly"
