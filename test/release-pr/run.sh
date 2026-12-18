#!/usr/bin/env bash
# Runs the step "Release pull request check" of .github/workflows/release-pr.yml of this commit on release pull requests
# built in a scratch repository. Versions and changelogs alone have to give light=true. Every other change has to leave
# light unset, and a version that does not increase or lacks its changelog heading has to fail the step.
set -euo pipefail

root=$(cd "$(dirname "$0")/../.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
workflow=$root/.github/workflows/release-pr.yml

# The run block of the step: the lines after "run: |" that are indented deeper, without that indentation.
awk '
  /^ +(- )?name: Release pull request check$/ { step = 1; next }
  step && !body && /^ +run: \|$/ { body = 1; next }
  body {
    if ($0 == "") { print; next }
    match($0, /^ */)
    if (!indent) indent = RLENGTH
    if (RLENGTH < indent) exit
    print substr($0, indent + 1)
  }' "$workflow" > "$work/check.sh"
grep -q 'light=true' "$work/check.sh" || { echo "the step Release pull request check was not found in release-pr.yml"; exit 1; }

failed=0

# The job runs only for the release App on its own branch: each condition has to stay in the job-level if.
job_if=$(awk '/^    if: >-$/ { on = 1; next } on && /^    [a-z-]+:/ { exit } on' "$workflow")
for condition in "github.event_name == 'pull_request'" \
  'github.event.pull_request.head.repo.full_name == github.repository' \
  "startsWith(github.head_ref, 'release-please--branches--')" \
  'github.event.pull_request.user.login == inputs.bot' \
  'github.actor == inputs.bot'; do
  grep -qF "$condition" <<< "$job_if" || { echo "FAIL: the job-level if lacks: $condition"; failed=1; }
done

git_() { git -c user.name=test -c user.email=test@example.invalid -c commit.gpgsign=false -c core.hooksPath=/dev/null "$@"; }

# A released repository at 1.0.0: a root node package with a plugin manifest by glob, a README by path and a source file.
# base [command]: the command runs in the repository before the base commit.
base() {
  rm -rf "$work/repo"
  mkdir -p "$work/repo/plugins/a" "$work/repo/src"
  cd "$work/repo"
  git_ init -q -b main
  cat > release-please-config.json <<'EOF'
{
  "packages": {
    ".": {
      "release-type": "node",
      "extra-files": [
        { "type": "json", "path": "plugins/*/plugin.json", "jsonpath": "$.version", "glob": true },
        "README.md"
      ]
    }
  }
}
EOF
  echo '{ ".": "1.0.0" }' > .release-please-manifest.json
  printf '{\n  "name": "demo",\n  "version": "1.0.0",\n  "dependencies": {\n    "left": "^11.0.0"\n  }\n}\n' > package.json
  printf '{\n  "packages": {\n    "": {\n      "version": "1.0.0"\n    },\n    "node_modules/left": {\n      "version": "11.0.0"\n    }\n  },\n  "version": "1.0.0"\n}\n' > package-lock.json
  printf '{ "name": "a", "version": "1.0.0", "tags": ["x", "y"] }\n' > plugins/a/plugin.json
  printf '# demo\n\nnpm install demo@1.0.0\n' > README.md
  printf '# Changelog\n\n## [1.0.0](https://example.invalid/compare/v0.9.0...v1.0.0) (2026-12-01)\n\n* first\n' > CHANGELOG.md
  echo 'export const a = 1;' > src/app.ts
  echo 'docs: 1.0.0' > hosts.txt
  eval "${1:-:}"
  git_ add -A
  git_ commit -q -m base
  git_ checkout -q -b release-please--branches--main
}

# What release-please changes for 2.0.0.
bump() {
  sed -i.bak 's/"1.0.0"/"2.0.0"/' .release-please-manifest.json package.json plugins/a/plugin.json
  sed -i.bak 's/"version": "1.0.0"/"version": "2.0.0"/' package-lock.json
  sed -i.bak 's/demo@1.0.0/demo@2.0.0/' README.md
  printf '# Changelog\n\n## [2.0.0](https://example.invalid/compare/v1.0.0...v2.0.0) (2026-12-18)\n\n* second\n\n## [1.0.0](https://example.invalid/compare/v0.9.0...v1.0.0) (2026-12-01)\n\n* first\n' > CHANGELOG.md
  find . -name '*.bak' -delete
}

# expect <case> <light|full|fail> [allow] [derived]: commits the change made since base and runs the step on it.
expect() {
  local name=$1 want=$2 allow=${3:-} derived=${4:-} status=0 got
  git_ add -A
  git_ commit -q -m change --allow-empty
  : > "$work/out"
  BASE=$(git rev-parse main) HEAD=$(git rev-parse HEAD) ALLOW=$allow DERIVED=$derived GITHUB_OUTPUT=$work/out \
    bash "$work/check.sh" > "$work/log" 2>&1 || status=$?
  if [ "$status" != 0 ]; then got=fail; elif grep -qx 'light=true' "$work/out"; then got=light; else got=full; fi
  if [ "$got" = "$want" ]; then echo "ok: $name $(grep -ohE '(full CI|light): .*|::error.*' "$work/log" | head -n 1)"; else echo "FAIL: $name: $got, expected $want"; sed 's/^/  /' "$work/log"; failed=1; fi
}

base; bump
expect 'versions and changelog' light

base; bump; seq 1 50000 | sed 's/^/* entry /' >> CHANGELOG.md
expect 'a long changelog' light

base; bump; echo 'export const a = 2;' > src/app.ts
expect 'a source file' full

base; bump; printf '{\n  "name": "demo",\n  "version": "2.0.0",\n  "scripts": { "postinstall": "x" },\n  "dependencies": {\n    "left": "^11.0.0"\n  }\n}\n' > package.json
expect 'a script added to package.json' full

base; bump; sed -i.bak 's/\^11.0.0/^12.0.0/' package.json; rm package.json.bak
expect 'a dependency bump beside the version' full

base; bump; printf '{\n  "name": "a",\n  "version": "2.0.0",\n  "tags": [\n    "x",\n    "y"\n  ]\n}\n' > plugins/a/plugin.json
expect 'a reformatted manifest' full

base; bump; sed -i.bak '/\* first/d' CHANGELOG.md; rm CHANGELOG.md.bak
expect 'a changelog line removed' full

base; bump; sed -i.bak 's/"README.md"/"README.md", "src\/app.ts"/' release-please-config.json; rm release-please-config.json.bak
expect 'a changed release-please configuration' full

base; bump; chmod +x package.json
expect 'a mode change' full

base; bump; mkdir plugins/b; printf '{ "name": "b", "version": "2.0.0" }\n' > plugins/b/plugin.json
expect 'a new manifest' full

base; bump; echo 'docs: 2.0.0' > hosts.txt
expect 'a file outside the allowlist' full

base; bump; echo 'docs: 2.0.0' > hosts.txt
expect 'a version line in a file of allow' light 'hosts.txt'

base; bump; echo 'docs: 7' > hosts.txt
expect 'any edit to a derived file' light '' 'hosts.txt'

base; bump; echo 'docs: 7' > hosts.txt; echo 'export const a = 2;' > src/app.ts
expect 'a derived file beside a source file' full '' 'hosts.txt'

base; bump; echo 'docs: 7' > hosts.txt
expect 'a derived file the caller does not name' full '' 'src/app.ts'

base; bump; echo 'docs: 7' > hosts.txt; chmod +x hosts.txt
expect 'a derived file with a mode change' full '' 'hosts.txt'

base; bump; echo 'docs: 7' > derived.txt
expect 'a new derived file' full '' 'derived.txt'

base; bump; echo 'docs: 7' > hosts.txt
expect 'a derived entry with spaces around it' light '' '  hosts.txt  '

base; bump; echo 'docs: 7' > hosts.txt
expect 'a derived entry that is a glob' full '' '*.txt'

base; bump; echo 'export const a = 2;' > src/app.ts
expect 'a derived entry that is a folder' full '' 'src'

base; bump; printf 'x\n' > ' CHANGELOG.md'
expect 'a name with a space' full '*.md'

base "printf 'see 1.0.0\\n' > ':README.md'"; bump; printf 'anything\n' > ':README.md'
expect 'an edit to a name with a colon' full '*.md'

base "jq '.packages[\".\"][\"extra-files\"] = \"README.md\"' release-please-config.json > c.json && mv c.json release-please-config.json"
bump
expect 'a configuration of an unexpected shape' full

base; bump; sed -i.bak 's/"2.0.0"/"2.0.0-rc.1"/' .release-please-manifest.json; rm .release-please-manifest.json.bak
expect 'a prerelease version' full

base "jq '.packages[\".\"][\"skip-changelog\"] = true' release-please-config.json > c.json && mv c.json release-please-config.json"
bump; git_ checkout -q main -- CHANGELOG.md
expect 'a package with skip-changelog' light

base "jq '.[\"skip-changelog\"] = true | .packages[\".\"][\"skip-changelog\"] = false' release-please-config.json > c.json && mv c.json release-please-config.json"
bump
expect 'a package skip-changelog false under a root true' light

base; bump; printf 'anything\n' > -eCHANGELOG.md
expect 'a new file whose name starts with a hyphen' full '*.md'

base 'rm CHANGELOG.md'; bump; chmod +x CHANGELOG.md
expect 'a new executable changelog' full

base; echo 'export const a = 2;' > src/app.ts
expect 'no version change' full

base; bump; sed -i.bak 's/"2.0.0"/"0.9.0"/' .release-please-manifest.json; rm .release-please-manifest.json.bak
expect 'a version that does not increase' fail

base; bump; sed -i.bak 's/## \[2.0.0\]/## [2.0.1]/' CHANGELOG.md; rm CHANGELOG.md.bak
expect 'a changelog without the heading' fail

exit "$failed"
