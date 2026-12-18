#!/usr/bin/env bash
# Runs the two script steps of .github/workflows/pin-auto-merge.yml of this commit, as the job runs them, on stubbed
# Dependabot pull requests. Auto-merge has to be turned on only for a minor or patch update of the LandinHaus/workflows
# pins whose every commit Dependabot made, and turned off when an earlier run turned it on and the pull request no longer
# qualifies (a major update, another dependency, a commit by someone else, a run started by someone else), also when a
# GitHub API call fails. A stub stands in for gh and sleep; Ruby reads the workflow file.
set -euo pipefail

root=$(cd "$(dirname "$0")/../.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# The run block and env of each step, as the job sees them.
ruby -ryaml -e '
  steps = YAML.load_file(ARGV[0])["jobs"]["auto-merge"]["steps"]
  commits = steps.find { |s| s["id"] == "commits" } or abort "no step with id commits"
  decide = steps.find { |s| s["name"].to_s.start_with?("Turn auto-merge on") } or abort "no step that turns auto-merge on"
  File.write(File.join(ARGV[1], "commits.sh"), commits["run"])
  File.write(File.join(ARGV[1], "decide.sh"), decide["run"])
  File.write(File.join(ARGV[1], "decide.env"), %w[ENABLE DISABLE STATE].map { |k| "export #{k}=#{decide["env"][k].strip.inspect.gsub("$", "\\$")}\n" }.join)
' "$root/.github/workflows/pin-auto-merge.yml" "$work"

# gh api [--paginate] <path> [--jq <expr>] and gh api graphql -f id=... [-f head=...] -f query=..., answered from
# $STUB: commits.json for the pull request's commits, state.json for its auto-merge; each mutation is written to
# $STUB/actions. $STUB/fail names the calls that fail: commits, state (every time) or state1 (the first time).
mkdir "$work/bin"
cat > "$work/bin/gh" <<'STUB'
#!/usr/bin/env bash
set -euo pipefail
path='' expr='.' query='' head=''
fail=$(cat "$STUB/fail")
while [ $# -gt 0 ]; do
  case $1 in
    api | --paginate) shift ;;
    --jq) expr=$2; shift 2 ;;
    -f) case $2 in query=*) query=${2#query=} ;; head=*) head=${2#head=} ;; esac; shift 2 ;;
    *) path=$1; shift ;;
  esac
done
case $path in
  repos/owner/repo/pulls/7/commits)
    if [ "$fail" = commits ]; then echo "gh: HTTP 502" >&2; exit 1; fi
    jq -r "$expr" "$STUB/commits.json" ;;
  graphql)
    case $query in
      *enablePullRequestAutoMerge*)
        if [ "$head" != headsha ] || [[ $query != *expectedHeadOid* ]]; then echo "gh stub: enable without the head" >&2; exit 2; fi
        echo enable >> "$STUB/actions"; echo '{}' ;;
      *disablePullRequestAutoMerge*) echo disable >> "$STUB/actions"; echo '{}' ;;
      *autoMergeRequest*)
        if [ "$fail" = state ] || { [ "$fail" = state1 ] && [ ! -e "$STUB/state-failed" ]; }; then
          touch "$STUB/state-failed"; echo "gh: HTTP 502" >&2; exit 1
        fi
        jq -r "$expr" "$STUB/state.json" ;;
      *) echo "gh stub: unexpected query $query" >&2; exit 2 ;;
    esac ;;
  *) echo "gh stub: unexpected path $path" >&2; exit 2 ;;
esac
STUB
printf '#!/bin/sh\n' > "$work/bin/sleep"
chmod +x "$work/bin/gh" "$work/bin/sleep"

commit() { # <author> <committer> <verified>
  printf '{"sha":"%s","author":{"login":"%s"},"committer":{"login":"%s"},"commit":{"verification":{"verified":%s}}}' \
    "$(printf '%s' "$1$2$3" | shasum | cut -c1-40)" "$1" "$2" "$3"
}
bot=$(commit 'dependabot[bot]' web-flow true)
dep() { printf '{"dependencyName":"%s","updateType":"%s"}' "$1" "$2"; }
pin=LandinHaus/workflows/.github/workflows/gates.yml
minor=$(dep $pin version-update:semver-minor)

failed=0
# expect <case> <sender> <commits JSON> <dependencies JSON> <auto-merge on before: true|false> <outcome wanted>
#   [<failing call>]
# The outcome lists the mutations made, after "commits-failed" or before "decide-failed" when that step fails.
expect() {
  local name=$1 sender=$2 commits=$3 deps=$4 on=$5 want=$6 why got=''
  rm -rf "$work/stub"; mkdir "$work/stub"; : > "$work/stub/actions"; : > "$work/out"
  printf '%s' "${7:-}" > "$work/stub/fail"
  printf '%s' "$commits" > "$work/stub/commits.json"
  if [ "$on" = true ]; then echo '{"data":{"node":{"autoMergeRequest":{"enabledAt":"2026-12-18T00:00:00Z"}}}}'
  else echo '{"data":{"node":{"autoMergeRequest":null}}}'; fi > "$work/stub/state.json"
  # GitHub runs each step as bash -e; a failed commit step skips fetch-metadata and sets no output.
  if ! PATH="$work/bin:$PATH" STUB="$work/stub" GH_TOKEN=stub SENDER=$sender REPO=owner/repo NUMBER=7 \
    GITHUB_OUTPUT="$work/out" bash --noprofile --norc -e "$work/commits.sh" > "$work/log" 2>&1; then
    got='commits-failed'; : > "$work/out"; deps=''
  fi
  why=$(sed -n 's/^why=//p' "$work/out")
  # fetch-metadata runs only when the commit step found nothing; skipped, its output is empty.
  [ -z "$why" ] || deps=''
  if ! (. "$work/decide.env"; PATH="$work/bin:$PATH" STUB="$work/stub" GH_TOKEN=stub WHY=$why DEPENDENCIES_JSON=$deps \
    PR_ID=PR_x HEAD_SHA=headsha bash --noprofile --norc -e "$work/decide.sh") >> "$work/log" 2>&1; then
    echo decide-failed >> "$work/stub/actions"
  fi
  got=$({ [ -z "$got" ] || echo "$got"; cat "$work/stub/actions"; } | tr '\n' ' ' | sed 's/ $//')
  if [ "$got" = "$want" ]; then echo "ok   $name"
  else echo "FAIL $name: wanted mutations '$want', got '$got'"; cat "$work/log"; failed=1; fi
}

expect 'minor pin update' 'dependabot[bot]' "[$bot]" "[$minor]" false enable
expect 'patch updates of three pins' 'dependabot[bot]' "[$bot]" \
  "[$(dep $pin version-update:semver-patch),$(dep LandinHaus/workflows/.github/workflows/codeql.yml version-update:semver-patch),$(dep LandinHaus/workflows/actions/finish-release version-update:semver-patch)]" false enable
expect 'major pin update stays off' 'dependabot[bot]' "[$bot]" "[$(dep $pin version-update:semver-major)]" false ''
expect 'major pin update turns auto-merge off' 'dependabot[bot]' "[$bot]" "[$(dep $pin version-update:semver-major)]" true disable
expect 'pin update without update type' 'dependabot[bot]' "[$bot]" "[$(dep $pin '')]" false ''
expect 'another dependency in the group' 'dependabot[bot]' "[$bot]" "[$minor,$(dep actions/checkout version-update:semver-patch)]" true disable
expect 'a look-alike name' 'dependabot[bot]' "[$bot]" "[$(dep LandinHaus/workflows-fork/x.yml version-update:semver-patch)]" false ''
expect 'no dependencies found' 'dependabot[bot]' "[$bot]" '[]' false ''
expect 'a push by the owner turns auto-merge off' eikelandin "[$bot,$(commit eikelandin eikelandin true)]" "[$minor]" true disable
expect 'a commit by the owner, Dependabot run' 'dependabot[bot]' "[$bot,$(commit eikelandin eikelandin true)]" "[$minor]" true disable
expect 'a Dependabot-named commit not signed by GitHub' 'dependabot[bot]' "[$(commit 'dependabot[bot]' 'dependabot[bot]' false)]" "[$minor]" false ''
expect 'a Dependabot-named commit pushed by git' 'dependabot[bot]' "[$(commit 'dependabot[bot]' eikelandin true)]" "[$minor]" true disable
expect 'a run started by the owner, every commit Dependabot'"'"'s' eikelandin "[$bot]" "[$minor]" true disable
expect 'a Dependabot commit through web-flow, not verified' 'dependabot[bot]' "[$(commit 'dependabot[bot]' web-flow false)]" "[$minor]" true disable
expect 'the commits call fails' 'dependabot[bot]' "[$bot,$(commit eikelandin eikelandin true)]" "[$minor]" true 'commits-failed disable' commits
expect 'the state query fails once' 'dependabot[bot]' "[$bot]" "[$(dep $pin version-update:semver-major)]" true disable state1
expect 'the state query keeps failing' 'dependabot[bot]' "[$bot]" "[$(dep $pin version-update:semver-major)]" true decide-failed state

exit $failed
