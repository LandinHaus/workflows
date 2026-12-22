#!/usr/bin/env bash
# Checks .github/workflows/publish-npm.yml of this commit. Its two jobs: only `publish` holds id-token, and it checks out
# and builds nothing. Its steps Install and Pack, with a real npm and pnpm on scratch repositories: which packages are
# packed, in which order, and the manifests in the tarballs. Its step Publish with provenance, with a stub of npm: nothing
# is ever published.
set -euo pipefail

root=$(cd "$(dirname "$0")/../.." && pwd)
work=$(cd "$(mktemp -d)" && pwd -P)
trap 'rm -rf "$work"' EXIT
workflow=$root/.github/workflows/publish-npm.yml
failed=0
fail() { echo "FAIL: $1"; [ ! -f "$work/out" ] || cat "$work/out"; failed=1; }
expect() { # expect <case> <actual> <expected>
  [ "$2" = "$3" ] || { echo "FAIL: $1: got"; echo "$2"; echo "expected"; echo "$3"; failed=1; }
}

# The jobs, their permissions and their steps.
yq -o=json '.' "$workflow" > "$work/workflow.json"
query() { jq -c "$1" "$work/workflow.json"; }
expect 'inputs and defaults' "$(query '.on.workflow_call.inputs | map_values([.type, .required, .default])')" \
  '{"tag":["string",true,null],"node-version":["string",null,"24"],"build-command":["string",null,""],"environment":["string",null,""]}'
expect 'workflow permissions' "$(query .permissions)" '{}'
expect 'job permissions' "$(query '.jobs | map_values(.permissions)')" '{"pack":{"contents":"read"},"publish":{"id-token":"write"}}'
# shellcheck disable=SC2016 # GitHub expressions, not shell
expect 'job environments' "$(query '.jobs | map_values(.environment)')" '{"pack":null,"publish":"${{ inputs.environment }}"}'
expect 'steps of pack' "$(query '[.jobs.pack.steps[] | .name // (.uses | sub("@.*"; ""))]')" \
  '["actions/checkout","pnpm/action-setup","actions/setup-node","Install","Build","Pack","actions/upload-artifact"]'
expect 'steps of publish' "$(query '[.jobs.publish.steps[] | .name // (.uses | sub("@.*"; ""))]')" \
  '["actions/download-artifact","actions/setup-node","npm supports trusted publishing","Publish with provenance"]'
# shellcheck disable=SC2016 # GitHub expressions, not shell
expect 'publish takes the artifact of pack' "$(query '[.jobs.pack.outputs["artifact-id"], .jobs.publish.needs, (.jobs.publish.steps[0].with | .["artifact-ids"], .name)]')" \
  '["${{ steps.upload.outputs.artifact-id }}","pack","${{ needs.pack.outputs.artifact-id }}",null]'

for name in Install Pack 'Publish with provenance'; do
  jq -er --arg name "$name" '.jobs[].steps[] | select(.name == $name) | .run' "$work/workflow.json" > "$work/$name.sh"
done

# step <step> <use-pnpm> [<bin>]: runs the step in $work/repo as GitHub does, with the programs of <bin> first; its output
# goes to $work/out.
step() {
  (cd "$work/repo" && PATH="${3:+$3:}$work/tools/node_modules/.bin:$PATH" WORK="$work" RUNNER_TEMP="$work" USE_PNPM="$2" \
    DIRS="$work/dirs" PACKAGES="$work/packages" GITHUB_OUTPUT="$work/output" bash -e "$work/$1.sh") > "$work/out" 2>&1
}
pack() { rm -rf "$work/packages" "$work/output"; step Pack "$@"; }
manifest() { tar -xzOf "$work"/packages/"$1"/*.tgz package/package.json; }
packed() { # the names of the tarballs' packages, in order
  local dir
  for dir in "$work"/packages/*/; do manifest "$(basename "$dir")" | jq -r .name; done | paste -sd ' ' -
}
repo() { rm -rf "$work/repo"; mkdir "$work/repo"; }
package() { mkdir -p "$work/repo/$1"; echo "$2" > "$work/repo/$1/package.json"; } # package <folder> <manifest>

npm install --silent --no-audit --no-fund --prefix "$work/tools" pnpm@12.20.0
mkdir "$work/failing" "$work/stub"
printf '#!/bin/sh\necho "pnpm failed" >&2\nexit 1\n' > "$work/failing/pnpm"
chmod +x "$work/failing/pnpm"

# pnpm workspace: a depends on b, so b is packed first; c and d depend on each other, which stops nothing; the root comes
# last; a private package and one without a name stay out, and so does a folder outside the workspace. No lifecycle script
# runs.
scripts='"scripts": { "prepack": "touch ran", "prepare": "touch ran", "postinstall": "touch ran" }'
repo
package . '{ "name": "@demo/root", "version": "1.2.3" }'
package packages/a "{ \"name\": \"@demo/a\", \"version\": \"1.2.3\", $scripts,
  \"dependencies\": { \"@demo/b\": \"workspace:^\", \"ms\": \"catalog:\" } }"
package packages/b '{ "name": "@demo/b", "version": "1.2.3" }'
package packages/c '{ "name": "@demo/c", "version": "1.2.3", "dependencies": { "@demo/d": "workspace:*" } }'
package packages/d '{ "name": "@demo/d", "version": "1.2.3", "devDependencies": { "@demo/c": "workspace:*" } }'
package packages/private '{ "name": "@demo/private", "version": "1.2.3", "private": true }'
package packages/nameless '{}'
package examples/x '{ "name": "@demo/example", "version": "1.2.3" }'
printf 'packages:\n  - packages/*\ncatalog:\n  ms: ^2.1.3\n' > "$work/repo/pnpm-workspace.yaml"
(cd "$work/repo" && PATH="$work/tools/node_modules/.bin:$PATH" pnpm install --lockfile-only --ignore-scripts --no-frozen-lockfile) > "$work/out" 2>&1
step Install true || fail 'pnpm workspace: Install failed'
pack true || fail 'pnpm workspace: Pack failed'
expect 'pnpm workspace: packages' "$(packed | tr ' ' '\n' | sort | paste -sd ' ' -)" '@demo/a @demo/b @demo/c @demo/d @demo/root'
expect 'pnpm workspace: order' "$(packed | tr ' ' '\n' | grep -v '/[cd]$' | paste -sd ' ' -)" '@demo/b @demo/a @demo/root'
expect 'pnpm workspace: written out versions' "$(tar -xzOf "$work"/packages/*/demo-a-1.2.3.tgz package/package.json | jq -cS .dependencies)" \
  '{"@demo/b":"^1.2.3","ms":"^2.1.3"}'
expect 'pnpm workspace: lifecycle scripts' "$(find "$work/repo" -name ran)" ''
grep -qE '^artifact=npm-packages-[A-Za-z0-9]{8}$' "$work/output" || fail 'pnpm workspace: no artifact name'

# A package list that fails ends the step red, with nothing to upload.
if pack true "$work/failing"; then fail 'pnpm fails: the step passed'; fi
[ ! -e "$work/packages" ] || fail 'pnpm fails: something was packed'

# A private root leaves nothing to publish, which is red too.
repo
package . '{ "name": "@demo/root", "version": "1.2.3", "private": true }'
if pack false; then fail 'private root: the step passed'; fi
grep -q '::error::No package to publish' "$work/out" || fail 'private root: no error'

# One root package: with a pnpm-workspace.yaml that only holds settings, without one, and with npm. A nested package that
# belongs to no workspace stays out.
repo
package . "{ \"name\": \"@demo/single\", \"version\": \"1.2.3\", $scripts }"
package examples/x '{ "name": "@demo/example", "version": "1.2.3" }'
echo 'minimumReleaseAge: 10' > "$work/repo/pnpm-workspace.yaml"
pack true || fail 'pnpm, settings only: Pack failed'
expect 'pnpm, settings only' "$(packed)" '@demo/single'
rm "$work/repo/pnpm-workspace.yaml"
pack true || fail 'pnpm, no workspace: Pack failed'
expect 'pnpm, no workspace' "$(packed)" '@demo/single'
step Install false || fail 'npm, no lockfile: Install failed'
grep -q 'nothing to install' "$work/out" || fail 'npm, no lockfile: something was installed'
(cd "$work/repo" && npm install --package-lock-only --ignore-scripts) > "$work/out" 2>&1
step Install false || fail 'npm: Install failed'
pack false || fail 'npm: Pack failed'
expect 'npm' "$(packed)" '@demo/single'
expect 'one package: lifecycle scripts' "$(find "$work/repo" -name ran)" ''

# Publish. npm view answers from $work/registry, one name or name@version per line; the package broken answers E500. The
# step reads each tarball with the real npm's own code.
cat > "$work/stub/npm" <<'STUB'
#!/usr/bin/env bash
if [ "$1" = root ]; then echo "$NPM_ROOT"; exit 0; fi
if [ "$1" = view ]; then
  case $2 in broken*) echo 'npm error code E500' >&2; exit 1 ;; esac
  if grep -qxF -- "$2" "$WORK/registry"; then echo 1.0.0; exit 0; fi
  echo 'npm error code E404' >&2
  exit 1
fi
echo "npm $*" | sed "s|$WORK/packages/||" >> "$WORK/calls"
STUB
chmod +x "$work/stub/npm"
NPM_ROOT=$(npm root -g)
export NPM_ROOT
tarballs() { # tarballs <name@version>...: packs one per spec, as the job pack does
  local n=0 spec
  rm -rf "$work/packages"
  for spec in "$@"; do
    n=$((n + 1))
    mkdir -p "$work/packages/00$n" "$work/package"
    jq -n --arg name "${spec%@*}" --arg version "${spec##*@}" --argjson publishConfig "${config:-null}" '{$name, $version, $publishConfig}' > "$work/package/package.json"
    tar -czf "$work/packages/00$n/p.tgz" -C "$work" package
  done
}
publish() { : > "$work/calls"; step 'Publish with provenance' '' "$work/stub"; }
flags='--provenance --access public --ignore-scripts'

# The tarball npm packed above.
echo @demo/single > "$work/registry"
publish || fail 'packed by npm: the step failed'
expect 'packed by npm' "$(cat "$work/calls")" "npm publish 001/demo-single-1.2.3.tgz $flags"

# Only what is missing on npm is published, in order.
tarballs @demo/b@1.1.0 @demo/a@1.1.0 plain@1.1.0
printf '%s\n' @demo/a @demo/a@1.1.0 @demo/b plain > "$work/registry"
publish || fail 'one version on npm, two not: the step failed'
expect 'one version on npm, two not' "$(cat "$work/calls")" "npm publish 001/p.tgz $flags
npm publish 003/p.tgz $flags"
printf '%s\n' @demo/b@1.1.0 plain@1.1.0 >> "$work/registry"
publish || fail 'every version on npm: the step failed'
expect 'every version on npm' "$(cat "$work/calls")" ''

# A package that is not on npm yet: every other one is published, then the step fails with the owner's steps.
tarballs @demo/new@1.1.0 @demo/a@1.2.0
if publish; then fail 'not on npm yet: the step passed'; fi
expect 'not on npm yet' "$(cat "$work/calls")" "npm publish 002/p.tgz $flags"
grep -q '^::error::@demo/new is not on npm yet.*re-runs this job.*trusted publisher' "$work/out" || fail 'not on npm yet: no error with the steps'

# An answer of npm other than E404, no tarball, and a name that is no plain package name each fail and publish nothing.
tarballs broken@1.0.0 @demo/a@1.2.0
if publish; then fail 'npm answers E500: the step passed'; fi
expect 'npm answers E500' "$(cat "$work/calls")" ''
tarballs
if publish; then fail 'no tarball: the step passed'; fi
for name in --json github:demo/a demo/a git+https://x.invalid/a.git $'a\n::error::b' '@demo/a b'; do
  tarballs "$name@1.0.0"
  echo "$name" > "$work/registry"
  if publish; then fail "name $name: the step passed"; fi
  if grep -q '^::error::b' "$work/out"; then fail "name $name: it wrote a line of the log"; fi
  expect "name $name" "$(cat "$work/calls")" ''
done

# A tarball a build dependency wrote: a publishConfig npm would take a setting from fails and publishes nothing, also in a
# second manifest that npm reads and tar does not show as one. The publishConfig of a normal package passes.
echo @demo/a > "$work/registry"
for config in '{"proxy":"http://x"}' '{"@demo:registry":"http://x"}' '{"registry":"http://x"}' '["access"]' '"x"'; do
  tarballs @demo/a@1.2.0
  if publish; then fail "publishConfig $config: the step passed"; fi
  expect "publishConfig $config" "$(cat "$work/calls")" ''
done
config='{"access":"public","provenance":true,"registry":"https://registry.npmjs.org/","linkDirectory":true}'
tarballs @demo/a@1.2.0
publish || fail 'normal publishConfig: the step failed'
expect 'normal publishConfig' "$(cat "$work/calls")" "npm publish 001/p.tgz $flags"
mkdir "$work/other"
jq '.publishConfig = { proxy: "http://x" }' "$work/package/package.json" > "$work/other/package.json"
cp "$work/other/package.json" "$work/package/c:package.json"
for second in other/package.json package/c:package.json; do
  tar -czf "$work/packages/001/p.tgz" -C "$work" package/package.json "$second"
  if publish; then fail "second manifest $second: the step passed"; fi
  grep -q '::error::publishConfig of @demo/a@1.2.0' "$work/out" || fail "second manifest $second: no error"
  expect "second manifest $second" "$(cat "$work/calls")" ''
done
# npm reads git data from a .git in the tarball.
rm "$work/package/c:package.json"
mkdir "$work/package/.git"
echo "ref: $work/registry" > "$work/package/.git/HEAD"
tarballs @demo/a@1.2.0
if publish; then fail '.git in a tarball: the step passed'; fi
grep -q '::error::A tarball is refused: "it holds a .git"' "$work/out" || fail '.git in a tarball: no error'
expect '.git in a tarball' "$(cat "$work/calls")" ''

[ "$failed" -eq 0 ] && echo "publish-npm: all cases passed"
exit "$failed"
