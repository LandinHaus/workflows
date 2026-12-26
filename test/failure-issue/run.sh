#!/usr/bin/env bash
# Runs the step of .github/workflows/failure-issue.yml of this commit, as the job runs it, with a stub for gh that
# holds one open issue (or none) and answers the run's jobs, and the drift step of settings.yml, which keeps its issue
# the same way, with an issue list that fails. Ruby reads the workflow files.
set -euo pipefail

root=$(cd "$(dirname "$0")/../.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

ruby -ryaml -e '
  File.write(File.join(ARGV[1], "step.sh"), YAML.load_file(ARGV[0])["jobs"]["issue"]["steps"].fetch(0)["run"])
  File.write(File.join(ARGV[1], "drift.sh"), YAML.load_file(ARGV[2])["jobs"]["drift"]["steps"].fetch(0)["run"])
' "$root/.github/workflows/failure-issue.yml" "$work" "$root/.github/workflows/settings.yml"
mkdir "$work/bin"
cat > "$work/bin/gh" <<'STUB'
#!/usr/bin/env bash
case "$1 $2" in
  'api '*)
    [ "$JOBS" != refused ] || { echo '{"message":"Resource not accessible by integration"}'; exit 1; }
    [ "$JOBS" != outage ] || { echo '{"message":"Server Error"}'; exit 1; }
    while [ "$1" != --jq ]; do shift; done
    jq -r "$2" <<< "{\"jobs\":[{\"name\":\"a\",\"conclusion\":\"success\"},{\"name\":\"b\",\"conclusion\":\"$JOBS\"}]}" ;;
  'issue list') [ "$ISSUES" != outage ] || exit 1; echo "$ISSUES" ;;
  'issue '*) echo "$2" >> "$DID" ;;
esac
STUB
chmod +x "$work/bin/gh"

open='[{"number":7,"title":"Scheduled run failed: CI"}]'
failed=0
# expect <create|comment|close|none|exit 1> <failed input> <conclusion of a job, refused or outage> <open issues>
expect() {
  local got
  : > "$work/did"
  DID=$work/did JOBS=$3 ISSUES=$4 FAILED=$2 SUBJECT='Scheduled run' WORKFLOW=CI RUN_URL=u GH_REPO=o/r GITHUB_RUN_ID=1 \
    PATH="$work/bin:$PATH" bash --noprofile --norc -eo pipefail "$work/step.sh" > "$work/out" 2>&1 || echo "exit $?" >> "$work/did"
  got=$(cat "$work/did")
  if [ "${got:-none}" != "$1" ]; then echo "FAIL: failed=$2 job=$3 open=$4: ${got:-none}, expected $1"; cat "$work/out"; failed=1; fi
}
expect create true success '[]'
expect comment true success "$open"
expect close false success "$open"
expect none false success '[]'
expect close false skipped "$open"
expect comment false cancelled "$open"
expect create false timed_out '[]'
expect close false refused "$open"
expect 'exit 1' false outage "$open"
expect comment true outage "$open"

# The drift step, run as GitHub runs a step that names no shell: without pipefail. A failed issue list fails the step and
# changes no issue, whether the plan found a difference or not.
for changes in 0 1; do
  : > "$work/did"
  if DID=$work/did ISSUES=outage REPORT="changes: $changes, owner steps: 0, errors: 0" RUN_URL=u RUNNER_TEMP=$work \
    PATH="$work/bin:$PATH" bash -e "$work/drift.sh" || [ -s "$work/did" ]; then
    echo "FAIL: drift step, $changes changes, issue list failed: $(cat "$work/did")"; failed=1
  fi
done
exit "$failed"
