#!/usr/bin/env bash
# Runs the two script steps of .github/workflows/pin-auto-merge.yml of this commit, as the job runs them, on stubbed
# Dependabot pull requests. Auto-merge has to be turned on only for a minor or patch update of the LandinHaus/workflows
# pins whose every commit Dependabot made, and turned off when an earlier run turned it on and the pull request no longer
# qualifies (a major update, another dependency, a commit by someone else, a run started by someone else).
# A stub stands in for gh; Ruby reads the workflow file.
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

# gh api [--paginate] <path> [--jq <expr>] and gh api graphql -f id=... -f query=..., answered from $STUB:
# commits.json for the pull request's commits, state.json for its auto-merge; each mutation is written to $STUB/actions.
mkdir "$work/bin"
cat > "$work/bin/gh" <<'STUB'
#!/usr/bin/env bash
set -euo pipefail
path='' expr='.' query=''
while [ $# -gt 0 ]; do
  case $1 in
    api | --paginate) shift ;;
    --jq) expr=$2; shift 2 ;;
    -f) case $2 in query=*) query=${2#query=} ;; esac; shift 2 ;;
    *) path=$1; shift ;;
  esac
done
case $path in
  repos/owner/repo/pulls/7/commits) jq -r "$expr" "$STUB/commits.json" ;;
  graphql)
    case $query in
      *enablePullRequestAutoMerge*) echo enable >> "$STUB/actions"; echo '{}' ;;
      *disablePullRequestAutoMerge*) echo disable >> "$STUB/actions"; echo '{}' ;;
      *autoMergeRequest*) jq -r "$expr" "$STUB/state.json" ;;
      *) echo "gh stub: unexpected query $query" >&2; exit 2 ;;
    esac ;;
  *) echo "gh stub: unexpected path $path" >&2; exit 2 ;;
esac
STUB
chmod +x "$work/bin/gh"

commit() { # <author> <committer> <verified>
  printf '{"sha":"%s","author":{"login":"%s"},"committer":{"login":"%s"},"commit":{"verification":{"verified":%s}}}' \
    "$(printf '%s' "$1$2$3" | shasum | cut -c1-40)" "$1" "$2" "$3"
}
bot=$(commit 'dependabot[bot]' web-flow true)
dep() { printf '{"dependencyName":"%s","updateType":"%s"}' "$1" "$2"; }
pin=LandinHaus/workflows/.github/workflows/gates.yml
minor=$(dep $pin version-update:semver-minor)

failed=0
# expect <case> <sender> <commits JSON> <dependencies JSON> <auto-merge on before: true|false> <mutations wanted>
expect() {
  local name=$1 sender=$2 commits=$3 deps=$4 on=$5 want=$6 why got
  rm -rf "$work/stub"; mkdir "$work/stub"; : > "$work/stub/actions"; : > "$work/out"
  printf '%s' "$commits" > "$work/stub/commits.json"
  if [ "$on" = true ]; then echo '{"data":{"node":{"autoMergeRequest":{"enabledAt":"2026-12-18T00:00:00Z"}}}}'
  else echo '{"data":{"node":{"autoMergeRequest":null}}}'; fi > "$work/stub/state.json"
  if ! PATH="$work/bin:$PATH" STUB="$work/stub" GH_TOKEN=stub SENDER=$sender REPO=owner/repo NUMBER=7 \
    GITHUB_OUTPUT="$work/out" bash --noprofile --norc -e "$work/commits.sh" > "$work/log" 2>&1; then
    echo "FAIL $name: the commit step failed"; cat "$work/log"; failed=1; return
  fi
  why=$(sed -n 's/^why=//p' "$work/out")
  # fetch-metadata runs only when the commit step found nothing; skipped, its output is empty.
  [ -z "$why" ] || deps=''
  if ! (. "$work/decide.env"; PATH="$work/bin:$PATH" STUB="$work/stub" GH_TOKEN=stub WHY=$why DEPENDENCIES_JSON=$deps \
    PR_ID=PR_x bash --noprofile --norc -e "$work/decide.sh") >> "$work/log" 2>&1; then
    echo "FAIL $name: the decision step failed"; cat "$work/log"; failed=1; return
  fi
  got=$(tr '\n' ' ' < "$work/stub/actions" | sed 's/ $//')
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

exit $failed
