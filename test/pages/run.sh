#!/usr/bin/env bash
# Runs the step "Put main under /next/, without search indexing" of .github/workflows/pages.yml of this commit on a
# small built site. Without next-indexed every page under /next/ has to get the noindex tag, with it all but the named
# ones, and a name the build does not have has to fail. Ruby reads the workflow file.
set -euo pipefail

root=$(cd "$(dirname "$0")/../.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

ruby -ryaml -e '
  input = YAML.load_file(ARGV[0]).then { |y| y["on"] || y[true] }["workflow_call"]["inputs"].fetch("next-indexed")
  abort "next-indexed has to be empty by default" unless input["default"] == ""
  step = YAML.load_file(ARGV[0])["jobs"]["build"]["steps"].find { |s| s["name"] == "Put main under /next/, without search indexing" }
  abort "the step does not read next-indexed" unless step["env"]["NEXT_INDEXED"] == "${{ inputs.next-indexed }}"
  File.write(ARGV[1], step["run"])
' "$root/.github/workflows/pages.yml" "$work/step.sh"

failed=0
# expect <case> <next-indexed> <exit code> <text the output holds> <pages under /next/ without the tag, sorted>
expect() {
  local name=$1 indexed=$2 want=$3 text=$4 free=$5 rc=0 got=
  rm -rf "$work/site"
  mkdir -p "$work/site/root/build" "$work/site/next/build/docs"
  cd "$work/site"
  for page in check.html tune.html docs/check.html; do
    echo '<!doctype html><html><head><title>x</title></head></html>' > "next/build/$page"
  done
  echo '<!doctype html><html><head><title>x</title></head></html>' > root/build/index.html
  [ "$name" != 'a page without a head tag fails' ] || echo '<p>x</p>' > next/build/plain.html
  OUTPUT=build NEXT_INDEXED=$indexed bash --noprofile --norc -eo pipefail "$work/step.sh" > "$work/out" 2>&1 || rc=$?
  [ "$rc" -ne 0 ] || got=$(cd root/build/next && find . -name '*.html' -exec grep -L 'content="noindex"' {} + | sort | paste -sd ' ' -)
  if [ "$rc" -eq "$want" ] && [ "$got" = "$free" ] && [[ $(cat "$work/out") == *"$text"* ]] \
    && ! grep -q noindex root/build/index.html; then
    echo "ok   $name"
  else
    echo "FAIL $name: exit $rc, expected $want; without the tag: '$got', expected '$free'"
    sed 's/^/     | /' "$work/out"
    failed=1
  fi
}

expect 'by default every page gets the tag' '' 0 '' ''
expect 'the named pages stay without it' 'check.html tune.html' 0 '' './check.html ./tune.html'
expect 'a name the build does not have fails' 'check.html nope.html' 1 '::error::next-indexed names nope.html' ''
expect 'a page without a head tag fails' 'check.html' 1 '::error::pages under /next/ without a <head> tag for noindex: root/build/next/plain.html' ''

exit "$failed"
