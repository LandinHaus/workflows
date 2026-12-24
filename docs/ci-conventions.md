# CI conventions

The rules a repository follows when it calls the workflows of `LandinHaus/workflows`, for the owner and for agents that set up or change a repository.

## Required check

- Every repository has exactly one required check, the job `check` in `ci.yml`, built with `re-actors/alls-green`. The ruleset requires it with the source GitHub Actions (integration id `15368`).
- `check` runs with `if: always()` and lists every gate and product job in `needs`. A skipped job fails `check` unless it is named in `allowed-skips`.
- Affected-only builds: a monorepo computes the changed areas in an early job (`dorny/paths-filter` or `pnpm --filter "...[origin/main]"`), runs area jobs by `if:` and names them in `allowed-skips`:

  ```yaml
  check:
    if: always()
    needs: [gates, changes, app, firmware]
    runs-on: ubuntu-latest
    timeout-minutes: 5
    steps:
      - uses: re-actors/alls-green@<sha> # v1.3.0
        with:
          jobs: ${{ toJSON(needs) }}
          allowed-skips: app, firmware
  ```
- No workflow-level `paths:` filter on a workflow that reports a required check: a skipped workflow leaves the check pending.
- A required check that never reported blocks every merge, so the ruleset with `check` is applied after `ci.yml` ran once.
- CodeQL stays out of `needs`: the ruleset's code scanning rule enforces its result. The `codeql` job skips on `merge_group` (`if: ${{ github.event_name != 'merge_group' }}`): the rule does not gate a merge group, and CodeQL scans the merged tree on `push` to `main`.

## What runs and why

A check stays when it catches a fault no other job catches, or is a control the owner requires.

| Check | Runs on | Why it stays | Cost per run |
|---|---|---|---|
| actionlint, zizmor, the em dash and emoji check, dependency review and the title check (job `static`, one runner) | pull request, merge group and the weekly run; the last two on pull requests, the title also in a merge group | actionlint and zizmor audit the workflows, zizmor as the security audit the owner requires, and its weekly run reports new advisories for pinned actions; the em dash and emoji check (opt in) keeps both out of tracked text | 20 s |
| dependency review (a step of `static`) | pull requests | vulnerabilities and licenses of new dependencies, required by the owner | 4 s |
| pull request title (a step of `static`) | pull requests and merge groups | release-please versions and the changelog come from the squash title; a wrong title releases nothing, silently, and a title edited after the last pull request run is caught in the queue | 4 s |
| pull request body (`pr-body`, opt in) | pull requests not opened by a bot | caught the missing `## Risk`, `## Linked issue` and the other template headings three times, each fixed by an edit | 3 s |
| CodeQL | every event except a merge group | required by the owner; the code scanning rule gates the pull request, not the merge group | 40 s |
| site gates (`a11y`, `perf`, `links`, opt in) | callers that build a site | no caller has turned them on; this repository proves them on `test/site` and `test/site-broken`, only on a pull request that changes them | 69 s and 63 s |
| `self-tests` | this repository | runs the scripts under `test/` that callers install or run, then the templates check: it fails when a template pin drifts, which starts `sync-template-pins.yml`, and runs actionlint on the templates | 21 s |

There is no typos check and no tests guard. Focused and skipped tests are caught by the lint rules of each repository's own linter: `no-focused-tests` and `no-disabled-tests` of the test framework's lint plugin, or `noFocusedTests` and `noSkippedTests` in Biome. Deleting a test file is a review decision.

## Events, permissions, timeouts, concurrency

- `ci.yml` triggers on `push` to `main`, `pull_request` with types `opened, reopened, synchronize`, `merge_group`, and weekly on `schedule` (`cron: '37 5 * * 1'`, `timezone: Europe/Berlin`). There is no `edited` type: it would rerun every job on each body edit, release-please's edit of the release pull request included. The title and body checks read the live pull request from the API, so "Re-run failed jobs" after a fix turns them green without a push. Every default branch requires GitHub's merge queue, so every workflow that defines a required check, and each job its `check` needs, runs on `merge_group` too: the queue waits for a check that never reports. A push to `main` runs CodeQL only: every other job, `check` included, has `if: ${{ github.event_name != 'push' }}` (`check` with `always() &&`), since the queue already ran them on the merged tree; no ruleset requires a check on a push. The dependency review and title steps of `static` run on pull requests only, and the `pr-body` job skips on every other event and starts no runner. Both are inside `gates.yml`, so the caller's `gates` job still succeeds and needs no entry in `allowed-skips`. In a merge group the title step reads the title of the queue entry's pull request from the API (its number is in the group's branch name, `gh-readonly-queue/<base>/pr-<number>-<sha>`) and applies the same types and subject pattern, so a title edited after the last pull request run is checked before the squash commit takes it; no `edited` trigger is needed. A job that filters by changed files reads a pull request's files from the API and a merge group's from the compare of `github.event.merge_group.base_sha` and `head_sha`, as the `scope` job of this repository's `ci.yml` does. `release-pr.yml` runs on `pull_request` only, so a merge group always runs full CI, also for a release pull request. CodeQL skips on `merge_group` (section Required check). A concurrency group holds `github.event_name` beside the pull request number or `github.ref`, so a push to `main` never replaces a pending weekly run. It keeps a merge group (its own ref, `gh-readonly-queue/...`) apart from the pull request runs; `cancel-in-progress` is true on `pull_request` only, so a merge group never cancels or is cancelled by a pull request run.
- `failure-issue.yml` keeps one open issue while the weekly run fails (section Scheduled run failures).
- The weekly run lets CodeQL apply new queries and zizmor's online audits report new advisories for pinned actions on code that did not change. GitHub turns a schedule off in a public repository after 60 days without activity (https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#schedule).
- Every workflow starts with `permissions: {}` and grants per job what that job needs. A called workflow can only lower the permissions its caller grants, so the caller grants the union the called jobs need (the table in the README).
- Every job sets `timeout-minutes` (gates 5, the site gates of `gates.yml` and the `site-broken` job of `ci.yml` 20, its `self-tests` job 15, CodeQL 30, npm publish 20, release-please 10, release-pr 5, finish-release 5, sync-template-pins 5, Pages build 30 and deploy 10, Scorecard 10).
- Pull request runs cancel superseded runs; runs on `main` never cancel: `cancel-in-progress: ${{ github.event_name == 'pull_request' }}`. This holds for every workflow that runs on `pull_request`, a separate `codeql.yml` included.
- CI jobs may cache package downloads (`cache` of `actions/setup-node`, `enable-cache` of `astral-sh/setup-uv`). A workflow that publishes or deploys sets none: a pull request run can restore `main`'s cache (https://docs.github.com/en/actions/reference/workflows-and-actions/dependency-caching), and zizmor's `cache-poisoning` audit flags it.
- `actions/checkout` runs with `persist-credentials: false`.
- Secrets are passed by name; `secrets: inherit` does not cross owners.

## Pins and versions

- Every `uses:` names a full 40-character commit SHA with the version as a comment: `uses: LandinHaus/workflows/.github/workflows/gates.yml@<sha> # v0.1.0`. No tag, no branch.
- The SHA of a release: `gh api repos/LandinHaus/workflows/commits/v0.1.0 --jq .sha`.
- Releases of this repository are immutable; a published tag cannot move.
- Dependabot keeps pins current with a cooldown of 3 days in every ecosystem (`templates/dependabot.yml`). The pins of `LandinHaus/workflows` have their own group, so they arrive as their own pull request.
- The caller's `pin-auto-merge.yml` runs on `pull_request` with `paths: ['.github/workflows/**']`, so only a pull request that changes a workflow starts it. `pin-auto-merge.yml` turns on auto-merge for that pull request when it changes nothing but those pins, by a minor or patch update, and Dependabot made every commit (author `dependabot[bot]`, committer `web-flow`, signature verified); the ruleset adds it to the merge queue once `check` is green, and the queue merges it. A major update, a pull request that also changes any other dependency, and one with a commit by anyone else wait for the owner; a run that finds one turns auto-merge off, also when the owner turned it on, and the owner turns it on again after the last push. Auto-merge is bound to the head commit the run checked, so a later push needs a run of its own.
- `pin-auto-merge.yml` goes only into a repository whose ruleset requires `check`. It calls the GraphQL mutation `enablePullRequestAutoMerge`, not `gh pr merge --auto`, which merges at once when no required check is pending (cli/cli#8792). Without a pending required check GitHub refuses the mutation (`Pull request is in unstable status` or `clean status`), the job fails and nothing merges (observed 2026-11-04 in #26 and #27).
- Accepted risk: a compromised release of `LandinHaus/workflows` reaches every caller without a review, after the 3-day cooldown. Immutable releases, SHA pins, zizmor and the owner's review and merge of every change an agent makes to the shared workflows limit it.
- zizmor's `dependabot-cooldown` audit asks for 7 days. `gates.yml` writes a zizmor config with 3 days when the repository has none; a repository with its own `zizmor.yml` sets `rules.dependabot-cooldown.config.days: 3` there.
- Auto-merge turned on with `GITHUB_TOKEN` merges as `github-actions[bot]`, and GitHub starts no workflow for events caused by that token, so the pin merge itself runs no push workflow on `main`; the next push runs CI and release-please over it, and the weekly run runs CI (expected from GitHub's documentation, not yet observed).
- The templates pin each action they share with `.github/workflows` at the same SHA, and the templates steps of the `self-tests` job of `ci.yml` fail when a template drifts. Dependabot's `github-actions` ecosystem is documented for `/` (`/.github/workflows` and root `action.yml`, https://docs.github.com/en/code-security/reference/supply-chain-security/dependabot-options-reference#directories-or-directory), and cross-directory `group-by: dependency-name` skips security updates and cannot pair different subpath dependency names such as `github/codeql-action/init` and `github/codeql-action/upload-sarif`. Instead, `.github/workflows/sync-template-pins.yml` triggers via `workflow_run` after a failed `CI` run on a Dependabot pull request of this repository, applies the bumped SHAs and version comments from `.github/workflows/*.yml` to `templates/*.yml` via `scripts/sync-template-pins.mjs`, and commits them through GitHub's `createCommitOnBranch` mutation with `[dependabot skip]` in the commit body (so Dependabot can still rebase) using the release App token (`contents: write` only, required) so CI re-runs green automatically. `.github/dependabot.yml` groups `github/codeql-action*` major updates so `init` and `analyze` bump together; if a major security update ever splits them across pull requests, update the remaining subpath and `templates/scorecard.yml` together by hand.
- Manual bumps, which Dependabot does not see: the pins of `ossf/scorecard-action` in `templates/scorecard.yml`, the actionlint, ShellCheck and pyflakes release pins and SHA-256 checksums (in `gates.yml` and in the templates steps of `self-tests` in `ci.yml`), the zizmor version (in `gates.yml`), the dev container base image digest and pinned tool versions/checksums (in `.devcontainer/Dockerfile`), and the exact npm versions of `@axe-core/cli`, `@lhci/cli` and `linkinator` that the site gates run through `npx` (in `gates.yml`), each at least 3 days old like the Dependabot cooldown.

## Inputs

`gates.yml`:

| Input | Default | Use |
|---|---|---|
| `license-allow-list` | `MIT, MIT-0, Apache-2.0, BSD-2-Clause, BSD-3-Clause, ISC, 0BSD, BlueOak-1.0.0, CC0-1.0, Unlicense, Python-2.0, MPL-2.0, LGPL-2.1-or-later, LGPL-3.0-or-later, OFL-1.1` | SPDX ids a new dependency may carry (OFL-1.1 is the font license). A repository adds GPL or AGPL only on purpose, by passing the full list with them added. CC-BY-4.0 is allowed only per package, for third-party data, through `license-allow-packages`. |
| `license-allow-packages` | empty | comma-separated package URLs ([purl](https://github.com/package-url/purl-spec)) whose license dependency review skips, passed to `allow-dependencies-licenses` of [dependency-review-action](https://github.com/actions/dependency-review-action#configuration-options); for example `pkg:npm/caniuse-lite` |
| `fail-on-severity` | `high` | lowest vulnerability severity that fails dependency review |
| `pr-title-types` | `feat fix perf refactor docs test build ci chore revert style`, one per line | Conventional Commits types a title may use |
| `pr-title-subject-pattern` | empty | JavaScript regular expression the whole subject of a title (after the type and scope) matches, passed to `subjectPattern` of [action-semantic-pull-request](https://github.com/amannn/action-semantic-pull-request#configuration); empty checks no subject. The failure message names the pattern |
| `em-dash-emoji` | `false` | `true` fails when a tracked text file holds an em dash or an emoji (section Em dash and emoji) |
| `em-dash-emoji-skip` | `**/CHANGELOG.md` | [git glob pathspecs](https://git-scm.com/docs/gitglossary#Documentation/gitglossary.txt-glob), one per line, of tracked files `em-dash-emoji` skips; the default skips the changelogs release-please writes |
| `dependency-review` | `true` | dependency review on pull requests; `false` only in a private repository without GitHub Code Security (section Private repositories) |
| `a11y` | `false` | `true` runs axe on `site-urls` of the built site and fails on a serious or critical violation (section Site gates) |
| `perf` | `false` | `true` runs Lighthouse CI on `site-urls` of the built site and fails when a page misses a `perf-` budget |
| `links` | `false` | `true` checks every HTML page of the built site for broken internal links |
| `site-build-command` | empty | shell command that builds the site from the repository root, for example `npm ci --ignore-scripts && npm run build`; empty runs no build, for a site that is committed as built |
| `site-output` | empty | folder of the built site, relative to the repository root, for example `build`; needed when `a11y`, `perf` or `links` is `true` |
| `site-urls` | `/` | paths of the built site that `a11y` and `perf` audit, one per line, each starting with `/`, for example `/about.html` |
| `perf-min-score` | `0.9` | lowest Lighthouse performance score, 0 to 1, of each URL (the median of 3 runs; the size budgets use the same run) |
| `perf-max-total-kib` | `1600` | most KiB each URL transfers in all |
| `perf-max-script-kib` | `300` | most KiB of scripts each URL transfers |
| `pr-body` | `false` | `true` checks the body of a pull request not opened by a bot against the community template (section Pull request body) |

A gates call whose titles carry no em dash and no emoji (this repository's `ci.yml` passes the same pattern):

```yaml
jobs:
  gates:
    permissions: { contents: read, pull-requests: read }
    uses: LandinHaus/workflows/.github/workflows/gates.yml@<release-sha> # <version>
    with:
      pr-title-subject-pattern: ^[^\u2014\u2300-\u23FF\u2600-\u27BF\u2B00-\u2BFF\uFE0F\uD83C-\uD83E]+$
```

Dependency review and GitHub Actions: dependency review lists an action version change but finds no license data for it, so an action bump passes the default allow-list without an `allow-dependencies-licenses` exception (observed 2026-11-04 with dependency-review-action v5.0.0).

`codeql.yml`:

| Input | Default | Use |
|---|---|---|
| `languages` | `'["actions"]'` | JSON list of CodeQL languages, for example `'["actions", "javascript-typescript"]'` or `'["python"]'` |
| `build-mode` | `none` | `none`, `autobuild` or `manual` for every language of the call |
| `build-command` | empty | shell command that builds the code when `build-mode` is `manual` |
| `queries` | empty | query suite passed to CodeQL init, for example `security-and-quality` (maintainability and reliability queries on top of the security ones); empty runs the default suite |

A repository with compiled code calls `codeql.yml` twice: once with `build-mode: none` for `actions` and the interpreted languages, once with `languages: '["c-cpp"]'`, `build-mode: manual` and its build command. The C and C++ build with PlatformIO (`build-command: pio run`) is unverified: CodeQL's tracing of the PlatformIO cross-compiler has not been tested.

A CodeQL call with the `security-and-quality` suite:

```yaml
jobs:
  analyze:
    permissions: { security-events: write, contents: read, actions: read }
    uses: LandinHaus/workflows/.github/workflows/codeql.yml@<release-sha> # <version>
    with:
      languages: '["actions", "javascript-typescript"]'
      queries: security-and-quality
```

`release-please.yml`:

| Input | Default | Use |
|---|---|---|
| `app-client-id` | empty | client ID of the owner's release GitHub App; empty reads the variable `RELEASE_APP_CLIENT_ID` in the job, which runs in the environment `release`. Without either the job writes a warning and opens the release pull request with `GITHUB_TOKEN`, and the owner approves its runs |
| `skip-github-release` | `false` | `true` passes `skip-github-release` to release-please, which then only keeps the release pull request open and creates no tag and no GitHub Release; the caller's own job creates them (below) |
| `skip-github-pull-request` | `false` | `true` passes `skip-github-pull-request` to release-please, which then only creates the release of a merged release pull request and leaves the release pull request as it is; for a repository that refreshes it on a schedule (below) |

Outputs, set when the run created a release. On a run without one, `released` is `false` and `tag` and `version` are empty; with `skip-github-release: true` all three are empty, since release-please then creates nothing. Test `released == 'true'`:

| Output | Value |
|---|---|
| `released` | `true` when release-please created at least one release |
| `tag` | tag of the release, of the root package when it released, else of the first path in release-please's `paths_released` |
| `version` | version of that release, for example `1.2.3` |

Secret `RELEASE_APP_PRIVATE_KEY`, passed by name: the App's private key. The job runs in the environment `release`, so it reads the key and the variable `RELEASE_APP_CLIENT_ID` from that environment (checklist step 2). A caller passes `app-client-id` only for an App whose client ID is kept elsewhere. The App holds Contents, Pull requests, Issues and Workflows write: the API refuses to create a release with `403 Resource not accessible by integration` when the released commit adds or modifies a file under `.github/workflows/` relative to the default branch, which a run after a later merge, or a rerun, meets whenever main changed a workflow since (https://docs.github.com/en/rest/releases/releases#create-a-release). Grant the App Workflows write and accept it on each owner before a caller's pin moves here: the token step fails when the installation lacks a permission it asks for.

```yaml
jobs:
  release-please:
    permissions: { contents: write, pull-requests: write, issues: write }
    uses: LandinHaus/workflows/.github/workflows/release-please.yml@<release-sha> # <version>
    secrets:
      RELEASE_APP_PRIVATE_KEY: ${{ secrets.RELEASE_APP_PRIVATE_KEY }}
```

A later job reads the outputs, for example `publish-npm.yml` with `tag: ${{ needs.release-please.outputs.tag }}` and `if: ${{ needs.release-please.outputs.released == 'true' }}`.

A repository that creates its Release in its own job, for example with its own tag and title, runs that job first and release-please after it, which then finds the new tag and opens the next release pull request. Its own job, not `release-please.yml`, gives the version to later jobs:

```yaml
jobs:
  release:
    # creates the tag and the GitHub Release of a merged release pull request; outputs version
  release-please:
    needs: release
    if: ${{ !cancelled() }}
    permissions: { contents: write, pull-requests: write, issues: write }
    uses: LandinHaus/workflows/.github/workflows/release-please.yml@<release-sha> # <version>
    with:
      skip-github-release: true
    secrets:
      RELEASE_APP_PRIVATE_KEY: ${{ secrets.RELEASE_APP_PRIVATE_KEY }}
```

`templates/release.yml` and `templates/release-npm.yml` call `release-please.yml` as above.

A repository that merges several times a day refreshes its release pull request once a day and on a manual run instead of after every push (the handbook's decision 0020). Its push run only releases a merged release pull request; the scheduled and manual runs also refresh the release pull request, and release a merged one a failed push run left. Before merging the release pull request, the owner runs the workflow by hand and waits for the pull request's checks, so the release lists every change on `main`. This repository's `release.yml` does so:

```yaml
on:
  push:
    branches: [main]
  schedule:
    - cron: '7 6 * * *'
      timezone: Europe/Berlin
  workflow_dispatch:
jobs:
  release-please:
    permissions: { contents: write, pull-requests: write, issues: write }
    uses: LandinHaus/workflows/.github/workflows/release-please.yml@<release-sha> # <version>
    with:
      skip-github-pull-request: ${{ github.event_name == 'push' }}
    secrets:
      RELEASE_APP_PRIVATE_KEY: ${{ secrets.RELEASE_APP_PRIVATE_KEY }}
```

`actions/finish-release`, a composite action, gives a release created by release-please the name and notes of the release standard (https://github.com/LandinHaus/handbook/blob/main/docs/decisions/0020-release-process.md): it names the GitHub Release `<repository> v<version>` and rewrites its notes as one flat list, breaking changes first and marked `**Breaking:**`, each entry with the link to its pull request and without headings or commit links. The note of a `BREAKING CHANGE:` footer, which release-please writes without a link, gets the pull request of the commit whose footer it is (read from the tag's 100 newest commits) and replaces that pull request's other entry. `CHANGELOG.md` and the release pull request keep release-please's format. It runs in a job of its own after the job that created the release, so a failed rename reruns alone and holds back no publish job; a rerun leaves flat notes as they are. Immutable releases still accept a new title and notes (https://docs.github.com/en/code-security/supply-chain-security/understanding-your-software-supply-chain/immutable-releases). The templates run it; a caller of `release-please.yml` adds the same job:

```yaml
  finish:
    needs: release-please
    if: ${{ needs.release-please.outputs.released == 'true' }}
    runs-on: ubuntu-latest
    timeout-minutes: 5
    permissions: { contents: write }
    steps:
      - uses: LandinHaus/workflows/actions/finish-release@<release-sha> # <version>
        with:
          tag: ${{ needs.release-please.outputs.tag }}
```

`templates/release-please-config.json` holds the configuration every repository shares. Copy it to the repository root as `release-please-config.json`, replace `<repository>` with the repository name, set `release-type` (`node` for an npm package, `python` for a Python project) and list every other versioned file of the repository in the root package's `extra-files`, so all packages carry the one version.

`publish-npm.yml`:

| Input | Default | Use |
|---|---|---|
| `tag` | required | release tag to check out and publish |
| `node-version` | `24` | Node.js for `setup-node`; trusted publishing needs npm 11.5.1 or later, which Node 24 and later bring (Node 22 ships npm 10); the publish job fails on an older npm |
| `build-command` | empty | shell command that builds the packages after install; empty runs no build |
| `environment` | empty | GitHub environment the publish job runs in, for example `npm`, so its deployment branch policy limits which branches can publish (section Publishing to npm); empty runs the job in no environment |

`pin-auto-merge.yml`: no inputs.

`pages.yml`:

| Input | Default | Use |
|---|---|---|
| `tag-pattern` | `^v[0-9]+[.][0-9]+[.][0-9]+$` | regular expression (jq `test`) a release tag matches; the newest published release that matches, by publish date and without drafts (and without prereleases unless `include-prereleases` is `true`), is built at the root |
| `include-prereleases` | `false` | `true` lets a published prerelease be the newest release, for a project that ships prereleases; `false` picks only full releases |
| `build-command` | required | shell command that sets up and builds the site from the repository root, for example `npm ci --ignore-scripts && npm run build`; it runs with the tools of the `ubuntu-latest` runner. A deploy runs the `build-command` and `output` of `main` on the release tag too, so a tooling change on `main` deploys once a release contains it |
| `output` | required | folder the build writes the site to, relative to the repository root, for example `build` |
| `next-variable` | `SITE_NEXT` | name of the environment variable set to `true` for the build of `main` under `/next/`; the root build and a pull request build leave it unset, so the build sets its base path and other `/next/` settings from it |

## Scheduled run failures

`failure-issue.yml` keeps one open issue, `Scheduled run failed: <workflow name>`, while a workflow's scheduled run fails: the first failed run opens it, each later failed run adds a comment with its link, and the next run that passes closes it. A scheduled workflow's caller runs it as its last job, on `schedule` only, lists every job of the run in `needs` and grants `issues: write`; `failed` is true when one of them failed. A job past its `timeout-minutes` ends as `cancelled`; `failure-issue.yml` counts the run's cancelled and timed-out jobs itself, whatever `failed` says. It cannot read them in a private repository, whose caller counts `cancelled` in `failed`. The job stays out of `needs` of `check`, which a scheduled run does not gate. A rerun of a run (attempt 2 and up) changes no issue: it replays an older run, which would close the issue while a newer scheduled run fails, or reopen one a newer run closed. The next scheduled run decides.

```yaml
  failure-issue:
    needs: [check, codeql]
    if: ${{ !cancelled() && github.event_name == 'schedule' }}
    permissions: { issues: write }
    uses: LandinHaus/workflows/.github/workflows/failure-issue.yml@<release-sha> # <version>
    with:
      failed: ${{ contains(needs.*.result, 'failure') }}
```

A release workflow calls it with `subject: Release run`, which names the issue `Release run failed: <workflow name>`: a failed release on `main` is otherwise only a red run nobody watches. It reports a failed run on `main` and a run that releases, so a later push that releases nothing leaves the issue open. After a "Re-run failed jobs" that passes, the issue stays open until the next release or until someone closes it. `templates/release.yml` and `templates/release-npm.yml` end with this job; a repository with a release job of its own lists its jobs in `needs` and closes on the last one that publishes.

```yaml
  failure-issue:
    needs: [release-please, finish]
    if: >-
      ${{ !cancelled() && github.ref == 'refs/heads/main'
      && (contains(needs.*.result, 'failure') || contains(needs.*.result, 'cancelled')
      || needs.release-please.outputs.released == 'true') }}
    permissions: { issues: write }
    uses: LandinHaus/workflows/.github/workflows/failure-issue.yml@<release-sha> # <version>
    with:
      subject: Release run
      # A job past its timeout-minutes ends as cancelled.
      failed: ${{ contains(needs.*.result, 'failure') || contains(needs.*.result, 'cancelled') }}
```

## Site gates

`a11y`, `perf` and `links` are off by default. With any of them on, the job `site` of `gates.yml` runs `site-build-command`, serves `site-output` on `127.0.0.1` with Python's `http.server`, and runs each gate that is on against it, never against a deployed site. Each gate runs when an earlier one failed, and each lists its findings in the job summary with the page, the rule or budget and a link to its explanation.

- `a11y`: `@axe-core/cli` with the runner's Chrome and ChromeDriver, on each of `site-urls`. A serious or critical violation fails; moderate and minor ones do not.
- `perf`: `@lhci/cli` (`collect` with 3 runs per URL, then `assert`), on each of `site-urls`, with the performance score and the `resource-summary` total and script transfer sizes as budgets.
- `links`: `linkinator` on every `*.html` file under `site-output`. Every link outside the local server is skipped, so external links are not checked.
- The server maps a path to a file: `/about.html` and `/docs/` (its `index.html`) resolve; `/about` and a folder without `index.html` answer 404. A site whose links leave out `.html` fails `links`.
- When the server does not start, for example because port 8737 is taken, the job prints the last 50 lines of the server's output, which it writes to the runner's temporary folder, outside `site-output`.
- The tools run through `npx` with exact versions, from the runner's temporary folder, without install scripts and on Node 24; the caller's `.npmrc` and `lighthouserc` do not apply. Their own dependencies are not pinned.

A site call next to the usual gates, for a site that builds into `build`:

```yaml
jobs:
  gates:
    permissions: { contents: read, pull-requests: read }
    uses: LandinHaus/workflows/.github/workflows/gates.yml@<release-sha> # <version>
    with:
      a11y: true
      perf: true
      links: true
      site-build-command: npm ci --ignore-scripts && npm run build
      site-output: build
      site-urls: |
        /
        /docs/
      perf-max-script-kib: 200
```

This repository's `ci.yml` runs the three gates on `test/site`, which passes them, in a pull request only when it changes `gates.yml`, `ci.yml` or `test/site*`; the job `scope` decides, and every other event runs them. `test/site-broken` fails each of them: a button without a name (axe `button-name`, critical), a link to a missing page, and a script that blocks the main thread for 3 seconds (performance score about 0.56). A called workflow cannot be allowed to fail, so the job `site-broken` of `ci.yml` reads the serve and gate run blocks and the input defaults of the job `site` from `gates.yml` of the same commit with `yq`, runs them on `test/site-broken`, and passes only when each gate exits 1 with its expected finding: `button-name` for `a11y`, the `categories:performance` score row for `perf` and `/missing.html` for `links`. `check` lists it in `needs` and allows its skip.

## Pull request body

With `pr-body: true`, the job `pr-body` fails a pull request whose author is not a bot (Dependabot, release-please and `github-actions` open theirs without the template) when:

- its body lacks one of the headings `## Summary`, `## Linked issue`, `## Done when` and `## Risk`, the four sections of the community pull request template.
- its branch matches `^[a-z]+/[0-9]+-` (for example `fix/42-login`) and GitHub's closing issue references of the pull request lack that issue of the same repository. A `Closes #42` line in the body adds it.

The error names what to add. The job reads the body from the API, so "Re-run failed jobs" after a fix turns it green without a push. A caller that requires `check` covers it through `gates`; without `check` the required check is `<caller job> / pr-body`, for example `gates / pr-body`.

## Em dash and emoji

With `em-dash-emoji: true`, the job `static` fails when a tracked text file holds an em dash (U+2014) or an emoji, with an error on each file, line and column. The emoji ranges are the ones the title pattern above rejects: U+2300 to U+23FF, U+2600 to U+27BF, U+2B00 to U+2BFF, the variation selector U+FE0F and U+1F000 to U+1FBFF. Files with a NUL byte or invalid UTF-8 count as binary and are skipped, as are symbolic links, submodules and the files `em-dash-emoji-skip` names. The default skips every `CHANGELOG.md`: release-please writes its breaking-change heading with an emoji.

This repository's `ci.yml` turns it on. The job `self-tests` of `ci.yml` runs `test/em-dash-emoji/run.sh`, which reads the step from `gates.yml` of the same commit and runs it on scratch repositories. It passes only when clean, untracked, binary and skipped files pass and each em dash and emoji fails with its file, line and column.

## TypeScript standard check

The root package `@landinhaus/workflows` ships one bin, `tsconfig-standard`. It fails when a tracked `*tsconfig*.json`, or a config a project reference names, is not `strict`, turns a strict flag off, or misses `noUncheckedIndexedAccess`, `noImplicitOverride` or `noFallthroughCasesInSwitch`. It reads each config as the consumer's own `tsc --showConfig` resolves it.

A repository installs it as a dev dependency pinned to a release tag, without a registry:

```sh
npm install --save-dev --save-exact github:LandinHaus/workflows#v<version>
```

Its `typecheck` script runs `tsconfig-standard` before `tsc`. The package holds no dependencies, so the consumer's lockfile gains one entry. `test/tsconfig-standard/run.sh` runs the bin on passing and failing projects, and the job `tsconfig-standard` of `ci.yml` runs it.

## Release pull requests

`release-pr.yml` gives a release pull request of release-please a light CI run when it changes nothing but versions, changelogs and the caller's derived files. Its output `light` is `true` only then; on every other pull request, event and doubt it is empty, and the caller runs full CI.

The job runs only when the event is `pull_request`, the head branch is in the same repository and starts with `release-please--branches--`, and both the pull request's author and the account whose push or edit started the run (`github.actor`) are the release App (input `bot`, default `cedarloom-release[bot]`). On every other pull request it is skipped without a runner. A person who pushes onto the release branch gets full CI.

It then reads, from the merge base, `release-please-config.json` and `.release-please-manifest.json`, and `light` is `true` only when:

- every changed file has a plain name: letters, digits and `._/@+-`;
- the manifest at the head raises at least one package's version, each a plain `X.Y.Z` (a prerelease runs full CI);
- every changed file is on the allowlist: the manifest, each package's changelog (`changelog-path`, default `CHANGELOG.md`, none with `skip-changelog`), the files of its `release-type` (node: `package.json`, `package-lock.json`, `npm-shrinkwrap.json`; python: `pyproject.toml`, `setup.py`, `setup.cfg`; simple: `version.txt`), its `extra-files` (as globs where `glob` is `true`, from the repository root where the path starts with `/`) and the inputs `allow` and `derived`;
- every changed file stays a regular file with mode `100644`; only a changelog may be new;
- a changelog only gains lines;
- in every other file but a `derived` one, each removed line with the old version replaced by the new one (only where no digit or dot touches it) equals its added line. A dependency moved to another version, a new script, a reformatted file or any other edit runs full CI. A dependency pinned at the package's own old version moves with it and stays light.

When the release App started the run, the job fails, and with it the caller's `check`, when a new version does not increase or its changelog has no `## [<version>]` heading. A configuration it cannot read runs full CI instead.

| Input | Default | Meaning |
|---|---|---|
| `bot` | `cedarloom-release[bot]` | login of the App that opens and updates the release pull request |
| `allow` | empty | more files a light release pull request may change, git glob pathspecs, one per line; each still passes the version-line rule |
| `derived` | empty | files the caller's release workflow derives and writes onto the release branch, repository paths, one per line; a light run accepts any edit in place to them, so the caller checks each in a job that is not gated on `light`. Each path is exact, without a leading `/` or `./`, and names a data file: a file that CI runs or builds could carry any content |

The caller grants `contents: read`. Each workflow with heavy jobs calls it once and gates those jobs; a job skipped by `if` reports success, while a workflow skipped by a filter leaves its checks pending (https://docs.github.com/en/pull-requests/collaborating-with-pull-requests/collaborating-on-repositories-with-code-quality-features/troubleshooting-required-status-checks#handling-skipped-but-required-checks):

```yaml
  release-pr:
    permissions: { contents: read }
    uses: LandinHaus/workflows/.github/workflows/release-pr.yml@<release-sha> # <version>
  site:
    needs: release-pr
    # !cancelled() keeps the job when release-pr failed or skipped: then light is empty and the job runs.
    if: ${{ !cancelled() && needs.release-pr.outputs.light != 'true' }}
  check:
    if: always()
    needs: [gates, release-pr, site]
    runs-on: ubuntu-latest
    timeout-minutes: 5
    steps:
      - uses: re-actors/alls-green@<sha> # v1.3.0
        with:
          jobs: ${{ toJSON(needs) }}
          allowed-skips: ${{ needs.release-pr.outputs.light == 'true' && 'release-pr, site' || 'release-pr' }}
```

- Only the release App writes to the release branch. A file it derives there, beside release-please's commit, is named in `derived`; any other commit runs full CI on every rewrite.
- Gate only jobs that a version change cannot break: tests, builds, end-to-end and site builds. Keep the gates, CodeQL, dependency review, the title check, every check of generated files and the Windows jobs (which run on the release pull request, see the handbook's decision 0018) on the light path.
- Never gate a caller job whose inner job names are required checks, such as `gates`: its skipped run reports under the caller job's name only.
- Never gate CodeQL. A ruleset's code scanning rule blocks a pull request whose head has no CodeQL analysis, a light release pull request included.

This repository's `ci.yml` runs `test/release-pr/run.sh`, which reads the step from `release-pr.yml` of the same commit and runs it on release pull requests built in a scratch repository. It passes only when versions and changelogs alone are light, every other change runs full CI, and a version that does not increase or lacks its changelog heading fails. `check` lists it in `needs`.

## Community templates

`templates/community/` is the one source of the pull request template and the issue templates of every owner (CedarLoom, RangeFoundry, LandinHaus, filamend, eikelandin): `pull_request_template.md` and `ISSUE_TEMPLATE/` with the bug, feature and question forms, `config.yml` and `work.md`, a work item in the goal format of CedarLoom (`node plugins/cedarloom/skills/workflow/text.mts goal` in CedarLoom/cedarloom). GitHub applies them to every repository of the owner without its own `.github/ISSUE_TEMPLATE/` or pull request template (https://docs.github.com/en/communities/setting-up-your-project-for-healthy-contributions/creating-a-default-community-health-file).

A change is made here, then synced into each `<owner>/.github` by a pull request there:

```sh
gh repo clone <owner>/.github /tmp/<owner>-github
scripts/sync-community.sh /tmp/<owner>-github
```

The script replaces `.github/pull_request_template.md` and `.github/ISSUE_TEMPLATE/` of the clone, so a file removed here goes there too, and fills `<owner>` in `config.yml` from the clone's origin. A required heading of the `pr-body` job stays in the pull request template. The template's Summary holds one or two plain sentences, then a Before | After table with one row per user-visible change (screenshots of a changed view go in its cells), or the line "No user-visible change"; the `pr-body` job checks the headings only, so a body in the older form passes.

## Publishing to npm

`publish-npm.yml` publishes with provenance through npm trusted publishing (https://docs.npmjs.com/trusted-publishers): no npm token, no secret. The calling job grants `contents: read` and `id-token: write`, and the called workflow needs both: its job `pack` checks out the tag, installs, builds and packs with `contents: read` only, and its job `publish` holds `id-token: write`, checks out nothing, builds nothing and publishes the tarballs of `pack`. So a build dependency can still change what is packed, but cannot request a publish token. `templates/release-npm.yml` is a `release.yml` that calls it after release-please created a release.

- Install and pack run no lifecycle scripts: `prepack`, `prepare` and `prepublishOnly` do not run, so what a package needs before it is packed belongs in `build-command`.
- A `pnpm-lock.yaml` selects pnpm (the version from `packageManager`): `pack` packs every package of the workspace, the root included, and `pnpm pack` writes `workspace:` and `catalog:` versions out. Without a `pnpm-workspace.yaml`, or with one that lists no packages (pnpm 10 or later), that is the root package alone. Each package needs a `package.json`: a `package.yaml` or `package.json5` in its place fails the job. Without a `pnpm-lock.yaml` the job installs with `npm ci` when a `package-lock.json` or `npm-shrinkwrap.json` exists, and nothing otherwise, then packs the root package; npm workspaces are not published.
- A package with `"private": true`, or without a name or version, is left out. When none is left, `pack` fails. Set `"private": true` on a workspace root that is not for npm.
- npm takes every key of `publishConfig` as a setting of the publish, so `publish` fails on a packed `publishConfig` with a key other than `access`, `directory`, `executableFiles`, `linkDirectory`, `provenance`, `tag` and `registry` (https://registry.npmjs.org). `pnpm pack` moves its own keys, such as `exports`, out of `publishConfig`. A tarball with a `.git` at its root fails too; pnpm 10 packs one when `files` matches it, which `"!.git/**"` in `files` prevents.
- `publish` publishes a dependency before its dependents and skips a version that is already on npm, so "Re-run failed jobs" publishes only what is missing. Prerelease versions are not supported (npm refuses them without a dist-tag).
- A package that is not on npm yet (`npm view <name>` answers E404) is not published, and `publish` ends red after every other package is published, with the owner's steps in the error. Any other npm error, and a package list that fails, end the run red at once.
- Call it in the run that created the release (the template does): the provenance names the commit of the run that publishes, and the job builds the tag it is given.
- npm checks the filename of the calling workflow, not of `publish-npm.yml`. The trusted publisher of each package (npmjs.com, package settings, Trusted Publisher, GitHub Actions) names the organization, the repository, the caller's file (`release.yml`) and the environment the caller passes as `environment` (empty when it passes none), and allows `npm publish`. Provenance needs a public repository and a public package.
- A trusted publisher has no branch field (https://docs.npmjs.com/trusted-publishers/): without an environment, a run of the caller's file on any branch can publish. To keep publishing on the default branch, create the environment `npm` with deployment branch `main` only, pass `environment: npm` and name `npm` in the trusted publisher. GitHub then refuses the publish job on any other ref (the branch policy is matched against `GITHUB_REF` of the run), and npm refuses a token from a job outside `npm` (expected from npm's documentation, not yet observed). Create the environment before the first run that passes it: a run that names a missing environment creates it without protection rules (https://docs.github.com/en/actions/how-tos/deploy/configure-and-manage-deployments/manage-environments).

  ```yaml
  publish:
    needs: release-please
    if: ${{ needs.release-please.outputs.released == 'true' }}
    permissions: { contents: read, id-token: write }
    uses: LandinHaus/workflows/.github/workflows/publish-npm.yml@<release-sha> # <version>
    with:
      tag: ${{ needs.release-please.outputs.tag }}
      build-command: pnpm run build
      environment: npm
  ```
- An empty `environment` runs the job in no environment, as before the input existed: the OIDC token carries the same claims as a job without the key (no `environment` claim, a `sub` with the ref) and no deployment is created (observed in run 47076589823; GitHub's documentation does not say what an empty name does).
- First publish of a new package: npm adds a trusted publisher only to a package that exists (https://docs.npmjs.com/cli/v11/commands/npm-trust), so the owner publishes its first version by hand (`pnpm publish` in a pnpm repository, which writes `workspace:` versions out, else `npm publish`), from a checkout of its release tag, after the release run failed on it. A `publishConfig` with `provenance: true` needs `--provenance=false` on a local publish, since provenance comes only from CI. Then the owner re-runs the failed job, which finds the version on npm and passes, and sets the trusted publisher at most 2 days before the next release publishes: an unused trusted publisher expires and has to be deleted and created again (https://docs.npmjs.com/trusted-publishers). A publish that fails with an authentication error because the trusted publisher is missing or does not match is fixed by setting it and re-running the failed job of the release run.

This repository's `ci.yml` runs `test/publish-npm/run.sh`, which reads `publish-npm.yml` of the same commit. It checks the permissions and steps of both jobs, packs scratch repositories with a real npm and pnpm, and runs the publish step with a stub of `npm`, so nothing is published. It passes only when every public package is packed with its versions written out, a version already on npm is skipped, a package that is not on npm yet fails the step after every other one is published, and a failing package list or an npm error other than E404 fails. `check` lists it in `needs`.

## Publishing to Pages

`pages.yml` deploys one Pages artifact: the newest release at the root and `main` under `/next/`. `templates/pages.yml` is its caller.

- Events: the caller runs it on `pull_request` only when `ci.yml` builds no site, after each completed run of its Release workflow (`workflow_run`) and on `workflow_dispatch`. Only a `workflow_run` or `workflow_dispatch` run on `main` deploys; every other event builds the checked-out ref as the root site and deploys nothing. The caller's default branch is `main`: `workflow_run` runs on the default branch, and under any other name nothing deploys.
- No deploy on a push to `main` or on `release`: a release created with `GITHUB_TOKEN` starts no `release` run, and a run started from a tag may not deploy to the `github-pages` environment. The Release workflow runs on every push to `main`, so the deploy after it also covers changes to `main`. A pin merge made with `GITHUB_TOKEN` starts no Release run, so `/next/` shows it after the next push.
- A project that ships prereleases, such as tags `web-v0.3.0` marked as prerelease, passes both inputs; the newest of its prereleases and full releases is the root:

  ```yaml
  pages:
    permissions: { contents: read, pages: write, id-token: write }
    uses: LandinHaus/workflows/.github/workflows/pages.yml@<release-sha> # <version>
    with:
      tag-pattern: '^web-v[0-9]+[.][0-9]+[.][0-9]+$'
      include-prereleases: true
      build-command: npm ci --ignore-scripts && npm run build
      output: build
  ```
- The deploy fails when no published release matches `tag-pattern`, and the site stays as it was. A project switches over once a release that contains its site is published.
- On a deploy both builds get the release tag in `SITE_RELEASE_TAG`, for a version label or links to the tag's files; a build that does not deploy gets it empty.
- `/next/` is kept out of search: every page under it gets `<meta name="robots" content="noindex">` after its `<head>` tag, and its top-level `sitemap*.xml*` files, such as `sitemap.xml.gz`, are removed. A page without a `<head>` tag, such as a site verification file, fails the deploy; a build leaves such files out when the `next-variable` is set. The root sitemap comes from the release build.
- The build of `main` may not write a `next` folder into the root: the deploy fails when the release build already has one. Every build fails when it writes no `output` folder.
- `actions/upload-pages-artifact` leaves out hidden files and folders, such as `.well-known/`.
- The Pages build gates no merge: `needs` of `check` names only jobs of `ci.yml`.
- `pages.yml` sets no `concurrency`: the caller owns it. A deploy is never canceled; a newer run waits, and a newer waiting run replaces an older one.
- A deploy runs only while its build is current. The deploy job reads `main`'s head and the newest release by the same `tag-pattern` and `include-prereleases` rule as the build. When either changed since the build, it skips `deploy-pages` with a notice, so an older build never replaces a newer site, as when an older run is re-run. The next Pages run deploys. A change that starts no Release run, such as a pin merge made with `GITHUB_TOKEN` or a release published by hand, waits for it or for a manual run. While pushes to `main` come faster than a build and deploy, each run skips, and the last one deploys.
- Repository settings: the owner sets the Pages source "GitHub Actions" (checklist step 2); `settings/github.yml` limits the `github-pages` environment to the deployment branch `main`.
- The caller job grants `contents: read`, `pages: write` and `id-token: write`; the build job keeps `contents: read`, and only the deploy job, which runs no repository code, holds `pages: write` and `id-token: write`, beside `contents: read` for its freshness check. A pull request run skips the deploy job, so it still builds where its token is read-only, as for a fork (expected from GitHub's documentation, not yet observed; the first deploy through the called workflow is not yet observed either).
- The `workflow_run` trigger draws zizmor's `dangerous-triggers` finding in the caller; the template ignores it on that line, since the called workflow reads nothing of the triggering run.

## Allowlist

An owner or repository with the Actions policy `selected` and SHA pinning required allows GitHub-owned actions and names:

- `LandinHaus/workflows/.github/workflows/*@*` (one entry for every shared workflow; whether the wildcard matches a workflow path is not yet tested). Needed only by owners other than LandinHaus: a repository of the LandinHaus organization with the `selected` policy already allows workflows of its own owner (run 41813931310).
- `LandinHaus/workflows/actions/*@*` for `actions/finish-release`, which every release template runs. Like the entry above, needed by owners other than LandinHaus.
- the third-party actions used inside the shared workflows: `zizmorcore/zizmor-action@*`, `amannn/action-semantic-pull-request@*`, `dependabot/fetch-metadata@*`, `pnpm/action-setup@*`, `googleapis/release-please-action@*`
- the third-party actions of the templates the repository uses: `re-actors/alls-green@*`, `ossf/scorecard-action@*`, and `dorny/paths-filter@*` where an area filter runs

## Settings as code

`settings/github.yml` holds the GitHub settings of the public repositories of the five owners, and `scripts/settings.sh` compares it with the live settings. The workflow `settings.yml` runs it:

- on a pull request that changes the file, the script or the workflow: `plan`, whose job summary lists every `change` the merge would make, with the value now and the value wanted;
- after the merge to `main`: `apply`, in the environment `settings`, which sets each change and reads it back;
- every night: `plan`, which opens or updates the one open issue `Settings drift`, and closes it when nothing differs. To keep a value someone changed by hand, write it into the file; else the next merge sets it back.

The file has `defaults` for every repository, `repos` with what a repository adds or overrides (its allowlist entries beyond the default four, its environments and their deployment branches, `required_checks`), `orgs`, `org_defaults`, and `fork_policy_only` with the owners' public forks, of which it manages only the fork pull request policy. It manages:

| Scope | Settings |
|---|---|
| repository | merge methods (squash only, title as commit, branch deleted), auto-merge, issues on, wiki and classic projects off, secret scanning with push protection, Dependabot alerts and security updates, private vulnerability reporting, immutable releases, CodeQL default setup off (advanced setup), workflow token read only, approval for every fork pull request from an outside contributor, Actions policy `selected` with SHA pinning and the allowlist, the rulesets `main` and `tags: no move or delete`, a repository's own rulesets under its `rulesets` key, the environments' deployment branches |
| organization | Actions policy `selected` with SHA pinning and an allowlist that is the union of its repositories' allowlists, so a new repository starts fenced in (the policy covers the organization's private repositories too). Under it a repository reads the organization's list and cannot set its own (`409 Selected actions and workflows are already set at the organization or enterprise level`), so for an organization's repository the plan checks only that the list holds its entries; repositories of the user account keep their own list; workflow token; approval for every fork pull request from an outside contributor, and no fork pull request workflows in its private repositories; immutable releases for all repositories |
| `fork_policy_only` | a public fork: approval for every fork pull request from an outside contributor |
| every private repository, found live and never named in the file | no fork pull request workflows (`private_fork_prs` of `defaults`) |
| read only (`owner` lines) | 2FA required, members, outside collaborators, repositories missing from the file (archived ones aside) |

Every fork pull request from an outside contributor waits for the owner's approval before any workflow runs, on every repository of the five owners ([handbook decision 0025](https://github.com/LandinHaus/handbook/blob/main/docs/decisions/0025-fork-pull-request-approval.md)): an approved or merged first pull request must not let that contributor's later ones run unattended. Outside means neither a member or owner of the repository nor a member of its organization. A public repository holds `fork_approval: all_external_contributors` (GitHub's field `approval_policy`); the repositories of the user account eikelandin have no organization policy, so each holds it itself, and an organization's repositories hold it beside the organization's own. A private repository runs no fork pull request workflows (`private_fork_prs`); one that needs them runs each only after approval, without a write token or secrets. Pull requests of members and of Dependabot come from branches in the repository, not forks, and run without approval.

The plan lists every repository of each owner, private ones and forks included, so a new repository cannot slip through. A private repository gets the private policy without an entry. A public repository missing from the file is an `owner` line, and an error that fails the plan when its fork pull requests from outside contributors run unapproved. A listed or private repository whose live policy is weaker is a `change`: the nightly drift issue reports it, and the next apply sets it back. A plan with an App token fails when the App is installed on selected repositories only, since a new repository would go unseen.

This repository, its runs, job summaries and drift issue are public, so no private repository is named in them. A private repository appears as `private repository <n> of <count>` of its owner, numbered by repository id, the order of creation, so a number holds from run to run. A hash of its name would not do: guessing likely names reverses it. The owner sees the names in a local run with `SETTINGS_SHOW_PRIVATE=1`, with the error output of a failed write; the script ignores that variable in GitHub Actions. A repository under `repos` made private is an `owner` line by its number, `a managed repository is now private: remove it from settings/github.yml`, and the private rule covers it. An archived repository is skipped, with a `note` for one under `fork_policy_only` and an `owner` line for one under `repos`: the owner removes it from the file.

A repository can add rulesets under `rulesets`: CedarLoom/cedarloom holds the release refs of its generated plugin build ([handbook decision 0023](https://github.com/LandinHaus/handbook/blob/main/docs/decisions/0023-release-refs.md)), where only the App `cedarloom-release` creates the tags `plugin-v*` and updates the branch `stable`, and no one force pushes to `stable`, deletes it or moves a tag. Eight repositories restrict who creates release tags (`v*`): only the App `cedarloom-release`, which their release workflows use, and in CedarLoom/.github, whose releases the owner publishes by hand, administrators too. A ruleset counts as in place when it is active, covers the file's refs (`refs/heads/<default branch>` reads as `~DEFAULT_BRANCH`), has the file's bypass actors (none unless the file names some), and holds each rule type with each parameter the file names; parameters GitHub adds, rules of other types and other rulesets stay. GitHub shows who a ruleset's bypass actors are only to a token with write access ([Get a repository ruleset](https://docs.github.com/en/rest/repos/rules#get-a-repository-ruleset)), but its GraphQL API gives their number (`bypassActors.totalCount`) to a token that only reads. So the plan App compares the number: a bypass actor added or removed by hand is a `change`, on every managed ruleset. Limit: on a ruleset for which the file names bypass actors, one swapped for another, or a changed bypass mode, leaves the number the same, and the plan prints only a `note` line (the job summary and the drift issue show only the count of `note` lines). The next apply can read them and sets the file's actors back; a plan by hand with the owner's gh login shows them at once. An apply that finds a change in a ruleset but cannot read them writes nothing to it and reports an error. An apply writes the bypass actors of the file, never those it read. It does not manage labels (CedarLoom's setup creates them), secrets and variables, the Pages source, or any setting of a private repository or fork but its fork pull request policy. GitHub Free has no organization rulesets (`403 Upgrade to GitHub Team`), so rulesets stay per repository. The API cannot require 2FA, so the script only reports it.

The plan does not check that an allowlist still covers the actions a repository's workflows use: a pull request that drops an entry shows `allowlist removes`, and after the merge that repository's CI fails with "not allowed" until the entry is back. Nor does it wait for preconditions: a repository goes into the file only once its `check` and CodeQL have passed (checklist step 4).

Run it by hand with `bash scripts/settings.sh plan [owner|owner/repo ...]` (an `owner/repo` of `repos`; a fork or private repository is checked with its owner) (needs `gh`, `jq` and `yq`; it uses the gh login), and `bash scripts/settings.sh --self-test` offline.

Two GitHub Apps, each installed on all five owners with access to all repositories, give the workflow its tokens; each token asks only for the permissions below:

| App | Repository permissions | Organization permissions | Key and client ID |
|---|---|---|---|
| plan (read) | Administration: read, Actions: read, Metadata: read | Administration: read, Members: read | repository secret `SETTINGS_PLAN_APP_PRIVATE_KEY`, variable `SETTINGS_PLAN_APP_CLIENT_ID` |
| apply (write) | Administration: write, Actions: read, Metadata: read | Administration: write, Members: read | secret `SETTINGS_APPLY_APP_PRIVATE_KEY` and variable `SETTINGS_APPLY_APP_CLIENT_ID` of the environment `settings` |

The environment `settings` deploys from `main` only, so the write key never reaches a pull request. GitHub creates an environment without branch limits, so the owner creates `settings` with the deployment branch `main` and reads it back before adding its secret. The read key is a repository secret: a branch of this repository can read it and with it read the settings, not change them. Accepted risk, as in What agents must not change: a token that can merge a pull request here can also change settings through this file.

## Checklist for a new public repository

1. Copy the templates, except `pin-auto-merge.yml`, and `pages.yml` only into a repository with a site; set the release SHA (section Pins and versions).
2. A repository that releases: add `release-please-config.json` and `.release-please-manifest.json`, create the environment `release` with the deployment branch `main` only (an environment GitHub creates allows every branch), read it back with `gh api repos/<owner>/<repo>/environments/release/deployment-branch-policies --jq '[.branch_policies[].name]'` (prints `["main"]`), and only then set in it the variable `RELEASE_APP_CLIENT_ID` and the secret `RELEASE_APP_PRIVATE_KEY` of its owner's release GitHub App (the job of `release-please.yml`, which the release templates call, runs in it). A repository with a site also sets the Pages source "GitHub Actions" (Settings, Pages); `gh api repos/<owner>/<repo>/pages --jq .build_type` prints `workflow`.
3. Commit `AGENTS.md` ([the handbook's layout](https://github.com/LandinHaus/handbook/blob/main/docs/agents.md#agentsmd-layout)) and a `CLAUDE.md` that holds `@AGENTS.md`.
4. Open the first pull request. Once its `check` and CodeQL have passed, add the repository to `repos` in `settings/github.yml` by a pull request of this repository: the allowlist entries its workflows use beyond the defaults (section Allowlist), and its environments (`release`, `github-pages`, `npm`) with the deployment branch `main`. The plan of that pull request lists every setting it changes; the merge applies them, with the default-branch ruleset that requires `check` and CodeQL, and auto-merge.
5. In an organization, the owner then adds the merge queue to the `main` ruleset by hand, since `settings/github.yml` holds no queue rule: squash, every entry must pass, groups of 1 to 5 (wait 5 minutes), 2 builds at a time, 60 minute check timeout. A personal-account repository cannot use the queue.
6. Copy `pin-auto-merge.yml`.

## Private repositories

Private repositories are not named in `settings/github.yml`: the plan finds each one and sets only its fork pull request policy (section Settings as code). The owner sets the other `defaults` of that file by hand, without rulesets. On GitHub Free a private repository has no rulesets, so CI reports and cannot block a merge, and CodeQL, dependency review and secret scanning do not run. A private repository differs from the templates in two places:

- `ci.yml` calls `gates.yml` with `dependency-review: false`, has no `codeql` job and does not list it in `needs` of `failure-issue`: without GitHub Code Security, dependency review fails its job and the CodeQL upload fails, so `check` would stay red.
- No `pin-auto-merge.yml`: without a ruleset there is no required check for auto-merge to wait for.

Each private repository writes this deviation down with its substitute gates:

| Gate | Substitute |
|---|---|
| CodeQL for workflows | actionlint and zizmor |
| CodeQL for Python | ruff with `select = ["ALL"]` and basedpyright `recommended` |
| CodeQL for TypeScript | Oxlint with typed rules as errors and `tsc` strict |
| CodeQL for PHP (not analyzed by CodeQL) | `php -l` and PHPStan |
| Dependency review | Dependabot version updates and alerts, hash-pinned lockfiles |
| Secret scanning | gitleaks over the full history |

## What agents must not change

The agents' gh token on the owner's machine carries the `workflow` scope, so an agent can push a change under `.github/workflows/` and the files the workflows run. In every repository an agent pushes such a change only to a branch and opens a pull request. In this repository every change then waits for the owner's review and merge, because every caller runs what it releases. Any other repository names in its own `AGENTS.md` the paths that wait for the owner ([the handbook's decision 0015](https://github.com/LandinHaus/handbook/blob/main/docs/decisions/0015-shared-ci-workflows.md)). These are rules the agents follow, not GitHub controls: the ruleset requires no approving review, so the token could merge its own pull request once `check` is green, and a repository without a ruleset takes a push to `main`. Accepted risk: a pushed branch and a same-repository pull request run their own workflow files, with the permissions they ask for, before that review. Agents do not change rulesets, the Actions policy, the allowlist or repository settings directly; they propose a change to `settings/github.yml` in a pull request, and the owner's merge applies it (section Settings as code).

## Product-side tools the gates assume

The gates cover workflows, em dashes and emoji, dependencies and titles. Each product repository runs its own build, test, lint and format jobs and lists them in `needs` of `check`:

- pnpm workspaces for JavaScript and TypeScript, without Turborepo; affected-only runs through pnpm's filter or `dorny/paths-filter`
- Oxlint as the linter, with import rules for boundaries and cycles, plus knip
- Biome as the formatter
- no hosted code-quality scan as a gate
