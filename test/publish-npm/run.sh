#!/usr/bin/env bash
# Runs the steps "Install" and "Publish with provenance" of .github/workflows/publish-npm.yml of this commit with stubs of
# npm and pnpm. A package that is not on npm yet has to be skipped with a warning, a version that is on npm has to be
# skipped, every other package has to be published, and an npm error other than E404 has to fail the step.
set -euo pipefail

root=$(cd "$(dirname "$0")/../.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
workflow=$root/.github/workflows/publish-npm.yml

# step <name>: the run block of the step, the lines after "run: |" that are indented deeper, without that indentation.
step() {
  awk -v name="$1" '
    $0 ~ "^ +(- )?name: " name "$" { step = 1; next }
    step && !body && /^ +run: \|$/ { body = 1; next }
    body {
      if ($0 == "") { print; next }
      match($0, /^ */)
      if (!indent) indent = RLENGTH
      if (RLENGTH < indent) exit
      print substr($0, indent + 1)
    }' "$workflow"
}
step Install > "$work/install.sh"
step 'Publish with provenance' > "$work/publish.sh"
grep -q 'npm ci' "$work/install.sh" || { echo "the step Install was not found in publish-npm.yml"; exit 1; }
grep -q 'npm publish' "$work/publish.sh" || { echo "the step Publish with provenance was not found in publish-npm.yml"; exit 1; }

# npm view answers from $work/registry, one name or name@version per line; a name starting with broken answers E500.
mkdir "$work/bin"
cat > "$work/bin/npm" <<'EOF'
#!/usr/bin/env bash
if [ "$1" = view ]; then
  case $2 in broken*) echo 'npm error code E500' >&2; exit 1 ;; esac
  if grep -qxF "$2" "$WORK/registry"; then echo 1.0.0; exit 0; fi
  echo 'npm error code E404' >&2
  exit 1
fi
echo "npm $*" >> "$WORK/calls"
EOF
cat > "$work/bin/pnpm" <<'EOF'
#!/usr/bin/env bash
if [ "$*" = 'ls -r --depth -1 --json' ]; then cat "$WORK/pnpm-ls.json"; exit 0; fi
echo "pnpm $*" >> "$WORK/calls"
EOF
chmod +x "$work/bin/npm" "$work/bin/pnpm"

failed=0
# run <script> <use-pnpm>: runs the step in $work/repo; its output goes to $work/out, its calls to $work/calls.
run() {
  : > "$work/calls"
  (cd "$work/repo" && PATH="$work/bin:$PATH" WORK="$work" RUNNER_TEMP="$work" USE_PNPM="$2" bash "$work/$1") > "$work/out" 2>&1
}
expect() { # expect <case> <expected calls>
  if [ "$(cat "$work/calls")" != "$2" ]; then
    echo "FAIL: $1: calls were"; cat "$work/calls"; echo "expected"; echo "$2"; cat "$work/out"; failed=1
  fi
}
repo() { # repo <name> <version>: a single root package
  rm -rf "$work/repo"; mkdir "$work/repo"
  printf '{ "name": "%s", "version": "%s" }\n' "$1" "$2" > "$work/repo/package.json"
}

# npm: a package that is not on npm yet is skipped with a warning
repo @demo/new 1.0.0
: > "$work/registry"
run publish.sh false || { echo "FAIL: npm, not on npm: the step failed"; cat "$work/out"; failed=1; }
expect 'npm, not on npm' ''
grep -q '::warning::@demo/new is not on npm yet' "$work/out" || { echo "FAIL: npm, not on npm: no warning"; failed=1; }

# npm: a version that is on npm is skipped
repo @demo/pkg 1.0.0
printf '@demo/pkg\n@demo/pkg@1.0.0\n' > "$work/registry"
run publish.sh false || { echo "FAIL: npm, version on npm: the step failed"; cat "$work/out"; failed=1; }
expect 'npm, version on npm' ''

# npm: a new version of a package on npm is published with provenance
repo @demo/pkg 1.1.0
run publish.sh false || { echo "FAIL: npm, new version: the step failed"; cat "$work/out"; failed=1; }
expect 'npm, new version' 'npm publish --provenance --access public --ignore-scripts'

# npm: an error other than E404 fails the step and publishes nothing
repo broken-pkg 1.0.0
if run publish.sh false; then echo "FAIL: npm, E500: the step passed"; failed=1; fi
expect 'npm, E500' ''

# pnpm: only the packages on npm are published; private ones, the workspace root and those not on npm yet are left out
repo root 1.0.0
touch "$work/repo/pnpm-workspace.yaml"
cat > "$work/pnpm-ls.json" <<EOF
[
  { "name": "root", "version": "1.0.0", "path": "$work/repo", "private": false },
  { "name": "@demo/a", "version": "1.0.0", "path": "$work/repo/packages/a", "private": false },
  { "name": "@demo/new", "version": "1.0.0", "path": "$work/repo/packages/new", "private": false },
  { "name": "@demo/private", "version": "1.0.0", "path": "$work/repo/packages/private", "private": true },
  { "name": "@demo/b", "version": "1.0.0", "path": "$work/repo/packages/b", "private": false }
]
EOF
printf 'root\n@demo/a\n@demo/b\n@demo/private\n' > "$work/registry"
run publish.sh true || { echo "FAIL: pnpm: the step failed"; cat "$work/out"; failed=1; }
expect 'pnpm' 'pnpm --filter @demo/a --filter @demo/b publish -r --provenance --access public --no-git-checks --ignore-scripts'
grep -q '::warning::@demo/new is not on npm yet' "$work/out" || { echo "FAIL: pnpm: no warning for @demo/new"; failed=1; }

# pnpm: nothing on npm yet publishes nothing
: > "$work/registry"
run publish.sh true || { echo "FAIL: pnpm, none on npm: the step failed"; cat "$work/out"; failed=1; }
expect 'pnpm, none on npm' ''

# pnpm without a workspace: the root package is the one package and publishes
repo single 1.0.0
echo "[{ \"name\": \"single\", \"version\": \"1.0.0\", \"path\": \"$work/repo\", \"private\": false }]" > "$work/pnpm-ls.json"
echo single > "$work/registry"
run publish.sh true || { echo "FAIL: pnpm, single package: the step failed"; cat "$work/out"; failed=1; }
expect 'pnpm, single package' 'pnpm --filter single publish -r --provenance --access public --no-git-checks --ignore-scripts'

# Install: npm ci only with a lockfile, pnpm with pnpm-lock.yaml
repo @demo/pkg 1.0.0
run install.sh false || { echo "FAIL: install without a lockfile failed"; cat "$work/out"; failed=1; }
expect 'install without a lockfile' ''
echo '{}' > "$work/repo/package-lock.json"
run install.sh false || { echo "FAIL: install with package-lock.json failed"; cat "$work/out"; failed=1; }
expect 'install with package-lock.json' 'npm ci --ignore-scripts'
run install.sh true || { echo "FAIL: install with pnpm failed"; cat "$work/out"; failed=1; }
expect 'install with pnpm' 'pnpm install --frozen-lockfile --ignore-scripts'

[ "$failed" -eq 0 ] && echo "publish-npm: all cases passed"
exit "$failed"
