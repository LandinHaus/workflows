#!/usr/bin/env bash
# Checks the steps of .github/workflows/release-please.yml of this commit: the release is created in a step of its own,
# and a failure while the next release pull request opens fails the job only when this run created no release. Else the
# caller's jobs after a release, such as the npm publish, are skipped, and a rerun finds nothing left to release.
set -euo pipefail

workflow=$(cd "$(dirname "$0")/../.." && pwd)/.github/workflows/release-please.yml
got=$(yq -o=json '.jobs.release-please.steps' "$workflow" | jq -c '.[] | select((.uses // "") | startswith("googleapis/release-please-action@"))
  | [.id, .if, .["continue-on-error"], .with["skip-github-release"], .with["skip-github-pull-request"]]')
# shellcheck disable=SC2016 # GitHub expressions, not shell
want='["release","${{ !inputs.skip-github-release }}",null,null,true]
[null,"${{ !inputs.skip-github-pull-request }}","${{ steps.release.outputs.releases_created == '\''true'\'' }}",true,null]'
[ "$got" = "$want" ] || { printf 'FAIL: the release-please steps are\n%s\nexpected\n%s\n' "$got" "$want"; exit 1; }
