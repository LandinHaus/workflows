#!/usr/bin/env bash
# actions/finish-release/flatten.mjs turns release-please's notes into one flat list, and leaves that list as it is.
set -euo pipefail

root=$(cd "$(dirname "$0")/../.." && pwd)
flatten() { node "$root/actions/finish-release/flatten.mjs"; }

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
echo "flatten: ok"
