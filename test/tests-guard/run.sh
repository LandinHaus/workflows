#!/usr/bin/env bash
# Runs the step "Tests guard" of .github/workflows/gates.yml of this commit on pull requests built in a scratch repository.
# A clean change and a moved test file have to pass. Each deleted test file, test file renamed away from its test name
# or folder, file renamed into a test file with .only(, new test file with .only(, and added .only( and .skip( has to fail with its file and line. The label tests-change-approved has to pass only when an admin added it. A
# stub stands in for gh.
set -euo pipefail

root=$(cd "$(dirname "$0")/../.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# The run block of the step: the lines after "run: |" that are indented deeper, without that indentation.
awk '
  /^ +name: Tests guard$/ { step = 1; next }
  step && !body && /^ +run: \|$/ { body = 1; next }
  body {
    if ($0 == "") { print; next }
    match($0, /^ */)
    if (!indent) indent = RLENGTH
    if (RLENGTH < indent) exit
    print substr($0, indent + 1)
  }' "$root/.github/workflows/gates.yml" > "$work/guard.sh"
grep -q 'tests-change-approved' "$work/guard.sh" || { echo "the step Tests guard was not found in gates.yml"; exit 1; }

# gh api <path> [--jq <expr>], answered from $STUB: events.json, and permission-<login>.json or a 404 for a login without one.
mkdir "$work/bin"
cat > "$work/bin/gh" <<'STUB'
#!/usr/bin/env bash
set -euo pipefail
echo "$*" >> "$STUB/calls"
path='' expr='.'
while [ $# -gt 0 ]; do
  case $1 in
    api | --paginate) shift ;;
    --jq) expr=$2; shift 2 ;;
    *) path=$1; shift ;;
  esac
done
case $path in
  repos/*/issues/*/events) fixture=$STUB/events.json ;;
  repos/*/collaborators/*/permission)
    user=${path#*/collaborators/}
    fixture=$STUB/permission-${user%/permission}.json
    [ -f "$fixture" ] || { echo 'gh: Not Found (HTTP 404)' >&2; exit 1; } ;;
  *) echo "gh stub: unexpected path $path" >&2; exit 2 ;;
esac
jq -r "$expr" "$fixture"
STUB
chmod +x "$work/bin/gh"

git_() { git -c user.name=test -c user.email=test@example.invalid -c commit.gpgsign=false -c core.hooksPath=/dev/null "$@"; }

# A base commit with two source files, one with .only(, and four test files, one with a skipped test, the shape every case starts from.
base() {
  rm -rf "$work/repo" "$work/stub"
  mkdir -p "$work/repo/src" "$work/repo/test" "$work/repo/__tests__" "$work/stub"
  echo '[]' > "$work/stub/events.json"
  cd "$work/repo"
  git_ init -q
  echo 'export const a = 1;' > src/app.ts
  printf '%s\n' "import { a } from './app';" "describe('a', () => {" "  it('is 1', () => expect(a).toBe(1));" \
  "  it.skip('is 2 later', () => expect(a).toBe(2));" '});' > src/app.test.ts
  echo 'export const helper = () => 1;' > test/helpers.js
  printf '%s\n' 'test("view", () => {' '});' > __tests__/view.tsx
  printf '%s\n' 'export {};' > 'test/a,b:c%d.test.ts'
  printf '%s\n' "it.only('draft', () => {});" > src/draft.ts
  git_ add -A
  git_ commit -q -m base
}

failed=0
# expect <case> <exit code> <text the output holds>...: commits the change made since base, runs the guard, checks the result.
expect() {
  local name=$1 want=$2 rc=0
  shift 2
  git_ add -A
  git_ commit -q -m change
  PATH="$work/bin:$PATH" STUB="$work/stub" GH_TOKEN=stub REPO=owner/repo NUMBER=7 \
    bash --noprofile --norc -eo pipefail "$work/guard.sh" > "$work/out" 2>&1 || rc=$?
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

# Approval fixtures: the label's events, out of order, and the role of each login.
labeled() {
  jq -n '[$ARGS.positional[] | split(" ") | {id: (.[0] | tonumber), event: .[1], actor: {login: .[2]}, label: {name: .[3]}}]' \
    --args "$@" > "$work/stub/events.json"
}
role() { jq -n --arg p "$2" '{permission: $p}' > "$work/stub/permission-$1.json"; }

base
printf '%s\n' "  it('is a number', () => expect(typeof a).toBe('number'));" >> src/app.test.ts
echo 'export const pick = (xs: number[]) => xs.only(1);' >> src/app.ts
echo 'Use it.skip( only on purpose.' > notes.md
expect 'clean change passes' 0 'No deleted test file and no added .only( or .skip(.'
[ ! -e "$work/stub/calls" ] || { echo 'FAIL clean change passes: it called gh'; failed=1; }

base
git_ rm -q test/helpers.js
expect 'deleted test file fails' 1 '::error file=test/helpers.js,title=Tests guard::test/helpers.js is a deleted test file'

base
git_ rm -q 'test/a,b:c%d.test.ts'
expect 'deleted test file with , : and % in its name fails' 1 '::error file=test/a%2Cb%3Ac%25d.test.ts,title=Tests guard::test/a,b:c%25d.test.ts is a deleted test file'

base
git_ mv src/app.test.ts src/moved.test.ts
mkdir test/unit && git_ mv test/helpers.js test/unit/helpers.js
expect 'moved test files pass, with their .skip( kept' 0 'No deleted test file and no added .only( or .skip(.'

base
git_ mv src/app.test.ts src/moved.test.ts
sed -i.bak 's/  it(/  it.only(/' src/moved.test.ts && rm src/moved.test.ts.bak
expect 'moved test file with an added .only( fails on its new path' 1 \
  '::error file=src/moved.test.ts,line=3,title=Tests guard::src/moved.test.ts:3 adds .only('

base
git_ mv src/app.test.ts src/app.fixture.ts
expect 'test file renamed to no test file fails' 1 \
  '::error file=src/app.fixture.ts,title=Tests guard::src/app.test.ts is a test file renamed to src/app.fixture.ts, which lost'

base
git_ mv src/app.test.ts test/app.ts
expect 'test file renamed from a test name to only a test folder fails' 1 \
  'src/app.test.ts is a test file renamed to test/app.ts, which lost the name or folder that made it one'

base
git_ mv 'test/a,b:c%d.test.ts' test/abc.ts
expect 'test file renamed from a test name and folder to only the folder fails' 1 \
  'test/a,b:c%25d.test.ts is a test file renamed to test/abc.ts, which lost the name or folder that made it one'

base
git_ mv src/draft.ts src/draft.test.ts
expect 'file renamed into a test file with its .only( fails' 1 \
  '::error file=src/draft.test.ts,line=1,title=Tests guard::src/draft.test.ts:1 adds .only('

base
printf '%s\n' "it('a', () => {});" "it.only('b', () => {});" > src/new.test.mts
expect 'new .mts test file with .only( fails' 1 '::error file=src/new.test.mts,line=2,title=Tests guard::src/new.test.mts:2 adds .only('

base
sed -i.bak 's/  it(/  it.only(/' src/app.test.ts && rm src/app.test.ts.bak
expect 'added .only( fails' 1 '::error file=src/app.test.ts,line=3,title=Tests guard::src/app.test.ts:3 adds .only('

base
printf '%s\n' 'test("view", () => {' '  describe.skip("a", () => {}); it.skip("b", () => {});' '});' > __tests__/view.tsx
expect 'added .skip( fails' 1 '::error file=__tests__/view.tsx,line=2,title=Tests guard::__tests__/view.tsx:2 adds .skip('

base
sed -i.bak 's/  it(/  it.only(/' src/app.test.ts && rm src/app.test.ts.bak
labeled '5 unlabeled admin1 other' '3 labeled admin1 tests-change-approved'
role admin1 admin
expect 'label added by an admin passes' 0 '::notice title=Tests guard::admin1, an admin of the repository, added the label tests-change-approved'

base
sed -i.bak 's/  it(/  it.only(/' src/app.test.ts && rm src/app.test.ts.bak
labeled '4 labeled writer1 tests-change-approved'
role writer1 write
expect 'label added by a writer fails' 1 'writer1 added the label tests-change-approved but is no admin' 'src/app.test.ts:3 adds .only('

base
git_ rm -q test/helpers.js
labeled '9 unlabeled admin1 tests-change-approved' '5 labeled admin1 tests-change-approved'
role admin1 admin
expect 'removed label fails' 1 'test/helpers.js is a deleted test file' 'an admin who approves it adds the label tests-change-approved'

exit "$failed"
