#!/usr/bin/env bash
# actions/finish-release/flatten.mjs turns release-please's notes into one flat list, and leaves that list as it is.
set -euo pipefail

root=$(cd "$(dirname "$0")/../.." && pwd)
flatten() { node "$root/actions/finish-release/flatten.mjs" "$@"; }

notes='## [0.10.0](https://github.com/o/r/compare/v0.9.0...v0.10.0) (2026-12-15)


### BREAKING CHANGES

* read agent from the CLI ([#358](https://github.com/o/r/issues/358))
* **ui:** drop the old view
  in favor of the new one ([#355](https://github.com/o/r/issues/355))
* read agent from the CLI ([#358](https://github.com/o/r/issues/358))

### Features

* **ui:** a Choices view ([#361](https://github.com/o/r/issues/361)) ([8f440e9](https://github.com/o/r/commit/8f440e96657810f75530777d530b55bd749e4fc7)), refs [#9](https://github.com/o/r/issues/9)
* read agent from the CLI ([#358](https://github.com/o/r/issues/358)) ([0a238a8](https://github.com/o/r/commit/0a238a80f3e157c16bfef764d3bfa7a2c20a069e)), refs [#12](https://github.com/o/r/issues/12)
* handle [#12](https://github.com/o/r/issues/12) on startup ([#70](https://github.com/o/r/issues/70)) ([1a2b3c4](https://github.com/o/r/commit/1a2b3c4))
* handle [#12](https://github.com/o/r/issues/12) on shutdown ([#71](https://github.com/o/r/issues/71)) ([5d6e7f8](https://github.com/o/r/commit/5d6e7f8))


### Bug fixes

* a fix without a pull request ([1234567](https://github.com/o/r/commit/1234567))
'
expected='* **Breaking:** read agent from the CLI ([#358](https://github.com/o/r/pull/358))
* **Breaking:** **ui:** drop the old view
  in favor of the new one ([#355](https://github.com/o/r/pull/355))
* **ui:** a Choices view ([#361](https://github.com/o/r/pull/361)), refs [#9](https://github.com/o/r/issues/9)
* handle [#12](https://github.com/o/r/issues/12) on startup ([#70](https://github.com/o/r/pull/70))
* handle [#12](https://github.com/o/r/issues/12) on shutdown ([#71](https://github.com/o/r/pull/71))
* a fix without a pull request'

got=$(printf '%s' "$notes" | flatten)
diff <(printf '%s\n' "$expected") <(printf '%s\n' "$got")
again=$(printf '%s\n' "$got" | flatten)
diff <(printf '%s\n' "$expected") <(printf '%s\n' "$again")
[ -z "$(printf '' | flatten)" ]

# A BREAKING CHANGE footer's note takes the pull request of its commit and replaces that pull request's other entry.
# The notes are release-please 17.12.1's output for these commits, without the warning sign before BREAKING CHANGES.
commits=$(mktemp)
trap 'rm -f "$commits"' EXIT
printf '%s' '["feat(api)!: remove field (#123)\n\nBREAKING CHANGE: old field was removed",
 "feat!: wrapped (#172)\n\nBREAKING CHANGE: wrapped note\ncontinues here",
 "feat!: move config (#150)\n\nBREAKING CHANGE: config moved, see (#7)",
 "fix: two footers (#151)\n\nBREAKING CHANGE: first one\n\nBREAKING-CHANGE: second one",
 "feat: same text new (#153)\n\nBREAKING CHANGE: shared note",
 "feat: same text old (#152)\n\nBREAKING CHANGE: shared note",
 "feat!: bang only (#131)",
 "feat: a direct push\n\nBREAKING CHANGE: drop node 18",
 "feat: drop old runtimes (#42)\n\nBREAKING CHANGE: drop node 18 support",
 "fix: plain (#5)"]' >"$commits"
notes='## [1.0.0](https://github.com/o/r/compare/v0.9.0...v1.0.0) (2026-12-15)


### BREAKING CHANGES

* **api:** old field was removed
* wrapped note continues here
* config moved, see ([#7](https://github.com/o/r/issues/7))
* second one
* shared note
* shared note
* bang only ([#131](https://github.com/o/r/issues/131))
* drop node 18
* drop node 18 support

### Features

* a direct push ([7abcdef](https://github.com/o/r/commit/7abcdef123456700000000000000000000000000))
* **api:** remove field ([#123](https://github.com/o/r/issues/123)) ([0abcdef](https://github.com/o/r/commit/0abcdef123456700000000000000000000000000))
* bang only ([#131](https://github.com/o/r/issues/131)) ([6abcdef](https://github.com/o/r/commit/6abcdef123456700000000000000000000000000))
* drop old runtimes ([#42](https://github.com/o/r/issues/42)) ([8abcdef](https://github.com/o/r/commit/8abcdef123456700000000000000000000000000))
* move config ([#150](https://github.com/o/r/issues/150)) ([2abcdef](https://github.com/o/r/commit/2abcdef123456700000000000000000000000000))
* same text new ([#153](https://github.com/o/r/issues/153)) ([4abcdef](https://github.com/o/r/commit/4abcdef123456700000000000000000000000000))
* same text old ([#152](https://github.com/o/r/issues/152)) ([5abcdef](https://github.com/o/r/commit/5abcdef123456700000000000000000000000000))
* wrapped ([#172](https://github.com/o/r/issues/172)) ([1abcdef](https://github.com/o/r/commit/1abcdef123456700000000000000000000000000))


### Bug Fixes

* plain ([#5](https://github.com/o/r/issues/5)) ([9abcdef](https://github.com/o/r/commit/9abcdef123456700000000000000000000000000))
* two footers ([#151](https://github.com/o/r/issues/151)) ([3abcdef](https://github.com/o/r/commit/3abcdef123456700000000000000000000000000))'
expected='* **Breaking:** **api:** old field was removed ([#123](https://github.com/o/r/pull/123))
* **Breaking:** wrapped note continues here ([#172](https://github.com/o/r/pull/172))
* **Breaking:** config moved, see ([#7](https://github.com/o/r/issues/7)) ([#150](https://github.com/o/r/pull/150))
* **Breaking:** second one ([#151](https://github.com/o/r/pull/151))
* **Breaking:** shared note ([#153](https://github.com/o/r/pull/153))
* **Breaking:** shared note ([#152](https://github.com/o/r/pull/152))
* **Breaking:** bang only ([#131](https://github.com/o/r/pull/131))
* **Breaking:** drop node 18
* **Breaking:** drop node 18 support ([#42](https://github.com/o/r/pull/42))
* a direct push
* plain ([#5](https://github.com/o/r/pull/5))'
got=$(printf '%s' "$notes" | flatten "$commits" https://github.com/o/r)
diff <(printf '%s\n' "$expected") <(printf '%s\n' "$got")
again=$(printf '%s\n' "$got" | flatten "$commits" https://github.com/o/r)
diff <(printf '%s\n' "$expected") <(printf '%s\n' "$again")
echo "flatten: ok"
