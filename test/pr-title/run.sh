#!/usr/bin/env bash
# Runs the "Pull request title of the merge group" step of .github/workflows/gates.yml of this commit, as the job runs
# it, with a stub for gh that answers the title of the queue entry's pull request. A title with an allowed type, an
# optional scope and `!`, and a subject matching the pattern passes; any other title, and a group branch without a
# pull request number, fail. Ruby reads the workflow file.
set -euo pipefail

root=$(cd "$(dirname "$0")/../.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

ruby -ryaml -e '
  steps = YAML.load_file(ARGV[0])["jobs"]["static"]["steps"]
  step = steps.find { |s| s["name"] == "Pull request title of the merge group" } or abort "no title step for a merge group"
  File.write(File.join(ARGV[1], "title.sh"), step["run"])
' "$root/.github/workflows/gates.yml" "$work"
mkdir "$work/bin"
printf '#!/bin/sh\nprintf "%%s\\n" "$TITLE_STUB"\n' > "$work/bin/gh"
chmod +x "$work/bin/gh"

types=$'feat\nfix\nci'
pattern='^[^\u2014]+$'
failed=0
# expect <0 or 1> <title> [group ref]
expect() {
  local want=$1 rc=0
  TITLE_STUB=$2 GROUP_REF=${3:-refs/heads/gh-readonly-queue/main/pr-12-0123abc} REPO=o/r TYPES=$types SUBJECT_PATTERN=$pattern \
    PATH="$work/bin:$PATH" bash --noprofile --norc -eo pipefail "$work/title.sh" > "$work/out" 2>&1 || rc=$?
  if [ "$rc" != "$want" ]; then echo "title '$2' (ref ${3:-default}) exited $rc, expected $want"; cat "$work/out"; failed=1; fi
}
expect 0 'fix(scope): the summary'
expect 0 'feat!: a breaking summary'
expect 1 'wip: not a type'
expect 1 'Update the readme'
expect 1 'fix(scope): the summary with a dash '$'\xe2\x80\x94'' here'
expect 1 'fix: ok title' refs/heads/gh-readonly-queue/main/no-number
exit "$failed"
