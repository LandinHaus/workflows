#!/usr/bin/env bash
# Runs the step "Em dash and emoji" of .github/workflows/gates.yml of this commit on scratch repositories. Text files
# without them, untracked, binary and skipped files have to pass. Each em dash and emoji in a tracked text file has to
# fail with its file, line and column. The characters are written as UTF-8 bytes, so this file holds none of them.
set -euo pipefail

root=$(cd "$(dirname "$0")/../.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# The run block of the step: the lines after "run: |" that are indented deeper, without that indentation.
awk '
  /^ +name: Em dash and emoji$/ { step = 1; next }
  step && !body && /^ +run: \|$/ { body = 1; next }
  body {
    if ($0 == "") { print; next }
    match($0, /^ */)
    if (!indent) indent = RLENGTH
    if (RLENGTH < indent) exit
    print substr($0, indent + 1)
  }' "$root/.github/workflows/gates.yml" > "$work/check.sh"
grep -q 'Em dash or emoji' "$work/check.sh" || { echo "the step Em dash and emoji was not found in gates.yml"; exit 1; }
# The default of the input em-dash-emoji-skip.
default_skip=$(awk '/^      em-dash-emoji-skip:$/ { input = 1 } input && /^        default:/ { sub(/^ *default: /, ""); gsub(/\047/, ""); print; exit }' \
  "$root/.github/workflows/gates.yml")
[ -n "$default_skip" ] || { echo "the input em-dash-emoji-skip has no default in gates.yml"; exit 1; }

dash=$'\xe2\x80\x94'
rocket=$'\xf0\x9f\x9a\x80'
warning=$'\xe2\x9a\xa0'

# A repository with clean text, release-please changelogs, an untracked file and a binary file.
base() {
  rm -rf "$work/repo"
  mkdir -p "$work/repo/docs" "$work/repo/packages/a"
  cd "$work/repo"
  git init -q
  printf '%s\n' '# Title' 'Plain text: a colon, not a dash.' > README.md
  printf '%s\n' "### $warning BREAKING CHANGES" > CHANGELOG.md
  printf '%s\n' "### $warning BREAKING CHANGES" > packages/a/CHANGELOG.md
  printf 'bin\0ary %s\n' "$dash" > docs/logo.bin
  ln -s README.md link.md
  git add -A
  printf '%s\n' "untracked $dash" > untracked.md
}

failed=0
# expect <case> <skip> <exit code> <text the output holds>...: stages the change made since base, runs the step.
expect() {
  local name=$1 skip=$2 want=$3 rc=0
  shift 3
  git add -A -- . ':!untracked.md'
  SKIP=$skip bash --noprofile --norc -eo pipefail "$work/check.sh" > "$work/out" 2>&1 || rc=$?
  local ok=1
  [ "$rc" -eq "$want" ] || { echo "FAIL $name: exit $rc, expected $want"; ok=0; }
  for text in "$@"; do
    grep -qF -- "$text" "$work/out" || { echo "FAIL $name: output lacks: $text"; ok=0; }
  done
  if [ "$ok" -eq 1 ]; then
    echo "ok   $name"
  else
    sed 's/^/     | /' "$work/out"
    failed=1
  fi
}

base
expect 'clean, untracked, binary and changelog files pass' "$default_skip" 0 'No em dash and no emoji in tracked text files.'

base
printf '%s\n' 'Line one.' "One $dash two." >> README.md
expect 'em dash fails' "$default_skip" 1 \
  '::error file=README.md,line=4,col=5,title=Em dash or emoji::README.md:4 holds an em dash (U+2014)'

base
printf '%s\n' "Launch $rocket" > 'docs/a,b:c.md'
expect 'emoji in a file with , and : in its name fails' "$default_skip" 1 \
  '::error file=docs/a%2Cb%3Ac.md,line=1,col=8,title=Em dash or emoji::docs/a,b:c.md:1 holds an emoji (U+1F680)'

base
expect 'changelogs fail without the skip' '' 1 'CHANGELOG.md:1 holds an emoji (U+26A0)' \
  'packages/a/CHANGELOG.md:1 holds an emoji (U+26A0)' '2 em dashes or emojis in tracked files'

exit "$failed"
