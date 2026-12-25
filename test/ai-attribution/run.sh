#!/usr/bin/env bash
# Runs the step "No AI attribution" of .github/workflows/gates.yml of this commit, as the job runs it, with a stub for gh
# that answers a pull request's text and commits. Every line of the failing example is reported, and the passing
# example, with people, bots, code and prose about the tools, reports none. Names are joined here from parts, so that
# this file holds no attribution, and the emoji is written as bytes for the em-dash-emoji check. Ruby reads the workflow file.
set -euo pipefail

root=$(cd "$(dirname "$0")/../.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

ruby -ryaml -e '
  steps = YAML.load_file(ARGV[0])["jobs"]["static"]["steps"]
  step = steps.find { |s| s["name"] == "No AI attribution" } or abort "no step No AI attribution"
  File.write(File.join(ARGV[1], "check.sh"), step["run"])
' "$root/.github/workflows/gates.yml" "$work"
mkdir "$work/bin"
# The stub applies the --jq filter of the step to the files pull.json and commits.json.
cat > "$work/bin/gh" <<'STUB'
#!/usr/bin/env bash
set -eu
case "$*" in */commits*) file=commits.json ;; *) file=pull.json ;; esac
jq -c "${!#}" "$STUB_DIR/$file"
STUB
chmod +x "$work/bin/gh"

# run <author> <text> <commit message> [commit author name] [address]: sets rc, writes $work/out
run() {
  jq -n --arg user "$1" --arg body "$2" '{user: {login: $user}, body: $body}' > "$work/pull.json"
  jq -n --arg message "$3" --arg name "${4:-A Person}" --arg email "${5:-person@example.com}" \
    '[{sha: "0123456789abcdef", commit: {message: $message, author: {name: $name, email: $email}}}]' > "$work/commits.json"
  rc=0
  STUB_DIR=$work GH_TOKEN=x REPO=o/r NUMBER=1 PATH="$work/bin:$PATH" \
    bash --noprofile --norc -eo pipefail "$work/check.sh" > "$work/out" 2>&1 || rc=$?
}

c=Clau; c=${c}de
x=Cod; x=${x}ex
g=Generated
by=Co-authored-by
robot=$'\xf0\x9f\xa4\x96'
failed=0

bad="$by: $c Opus 5 <noreply@anthropic.com>
$by: $c <81847+$c@users.noreply.github.com>
$by: Copilot <223556219+Copilot@users.noreply.github.com>
$by: Cursor Agent <cursoragent@cursor.com>
Assisted-by: $c:some-model
$g-by: OpenAI $x
$c-Session: https://example.com/1
https://$c.ai/code/session_0123
$robot $g with [$c Code](https://example.com)
_${g} by GitHub Copilot_
<sub>Created by $x</sub>
This PR was created with the help of $c."
count=$(wc -l <<< "$bad")
run someone "$bad" "fix: a thing

$bad"
[ "$rc" = 1 ] || { echo "the failing example exited $rc"; failed=1; }
while IFS= read -r line; do
  for where in 'Commit 012345678' 'The text'; do
    grep -qF "::$where holds the AI attribution \"$line\"" "$work/out" || { echo "not reported ($where): $line"; failed=1; }
  done
done <<< "$bad"
[ "$(grep -c '^::error' "$work/out")" = $((count * 2)) ] || { echo "not one error per line and place"; failed=1; }

good="$by: $c Martin <$c.martin@example.com>
$by: $c <$c@example.com>
$by: Max Cline <max@example.com>
$by: dependabot[bot] <49699333+dependabot[bot]@users.noreply.github.com>
Signed-off-by: dependabot[bot] <support@github.com>
This PR was generated with [Release Please](https://github.com/googleapis/release-please).
$c and $x now start in the same way, and Cursor is new. See https://$c.ai/code for the web app.
- Created by $x sessions: the folder is removed.
- Written by hand, then read by $c.
The hook removes \`$by: $c <noreply@anthropic.com>\` from a message.
\`$g with $c Code\` is refused.
\`\`\`text
$g with $c Code
$by: $c <noreply@anthropic.com>
\`\`\`

    $g with $c Code"
run someone "$good" "$good"
[ "$rc" = 0 ] || { echo "the passing example exited $rc"; cat "$work/out"; failed=1; }

# The author of a commit: an agent account fails, a bot passes (a person passes in the example above).
run someone 'A text' 'fix: a thing' "$c" noreply@anthropic.com
if [ "$rc" != 1 ] || [ "$(grep -c '^::error' "$work/out")" != 1 ] ||
  ! grep -qF "Commit 012345678 has the AI agent \"$c <noreply@anthropic.com>\" as its author. Commit it again" "$work/out"; then
  echo "the agent author exited $rc"; cat "$work/out"; failed=1
fi
run someone 'A text' 'fix: a thing' 'dependabot[bot]' '49699333+dependabot[bot]@users.noreply.github.com'
[ "$rc" = 0 ] || { echo "the bot author exited $rc"; cat "$work/out"; failed=1; }

# Dependabot quotes the release notes of other projects.
run 'dependabot[bot]' "$g with $c Code" 'chore(deps): bump a package'
[ "$rc" = 0 ] || { echo "Dependabot's text exited $rc"; cat "$work/out"; failed=1; }
exit "$failed"
