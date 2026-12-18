#!/usr/bin/env bash
# Runs bin/tsconfig-standard.mjs of this commit on scratch repositories with the TypeScript the consumers pin. A project
# that meets the standard has to pass. A config that turns a strict flag off or misses a required check has to fail
# with its path, also when only a project reference names it.
set -euo pipefail

root=$(cd "$(dirname "$0")/../.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
typescript_version=7.0.2

npm install --prefix "$work/ts" --no-save --no-audit --no-fund --ignore-scripts "typescript@$typescript_version" > /dev/null

# A scratch repository with the TypeScript above, the tracked files given as path and content pairs.
repo() {
  local dir="$work/$1"
  shift
  mkdir -p "$dir"
  git -C "$dir" init -q
  echo '{"type":"module"}' > "$dir/package.json"
  ln -s "$work/ts/node_modules" "$dir/node_modules"
  while [ $# -gt 0 ]; do
    mkdir -p "$(dirname "$dir/$1")"
    printf '%s\n' "$2" > "$dir/$1"
    git -C "$dir" add "$1"
    shift 2
  done
}

strict='{"compilerOptions":{"strict":true,"noUncheckedIndexedAccess":true,"noImplicitOverride":true,"noFallthroughCasesInSwitch":true},"files":["index.ts"]}'

repo pass tsconfig.json '{"files":[],"references":[{"path":"./app"}]}' app/tsconfig.json "$strict" app/index.ts 'export {};'
(cd "$work/pass" && node "$root/bin/tsconfig-standard.mjs") || { echo "a project that meets the standard failed"; exit 1; }

# The referenced config does not match *tsconfig*.json, so only the reference reaches it.
loose='{"compilerOptions":{"strict":true,"strictNullChecks":false},"files":["index.ts"]}'
repo fail tsconfig.json '{"files":[],"references":[{"path":"./app/build.json"}]}' app/build.json "$loose" app/index.ts 'export {};'
if out=$(cd "$work/fail" && node "$root/bin/tsconfig-standard.mjs" 2>&1); then
  echo "a referenced config that turns strictNullChecks off passed"
  exit 1
fi
for line in 'app/build.json: noUncheckedIndexedAccess is not true' 'app/build.json: strictNullChecks is false'; do
  grep -qxF "$line" <<< "$out" || { echo "missing: $line"; echo "$out"; exit 1; }
done
echo "tsconfig-standard: all cases behave"
