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
- CodeQL stays out of `needs`: the ruleset's code scanning rule enforces its result.

## Events, permissions, timeouts, concurrency

- `ci.yml` triggers on `push` to `main`, `pull_request` with types `opened, edited, reopened, synchronize`, `merge_group`, and weekly on `schedule` (`cron: '37 5 * * 1'`, `timezone: Europe/Berlin`). `edited` reruns the title check after a title change. Steps that need a pull request skip on the other events and their job still reports.
- The weekly run lets CodeQL apply new queries and zizmor's online audits report new advisories for pinned actions on code that did not change. GitHub turns a schedule off in a public repository after 60 days without activity (https://docs.github.com/en/actions/reference/workflows-and-actions/events-that-trigger-workflows#schedule).
- Every workflow starts with `permissions: {}` and grants per job what that job needs. A called workflow can only lower the permissions its caller grants, so the caller grants the union the called jobs need (the table in the README).
- Every job sets `timeout-minutes` (gates 5, CodeQL 30, npm publish 20, weekly release 120).
- Pull request runs cancel superseded runs; runs on `main` never cancel: `cancel-in-progress: ${{ github.event_name == 'pull_request' }}`.
- `actions/checkout` runs with `persist-credentials: false`.
- Secrets are passed by name (`secrets: app-private-key: ...`); `secrets: inherit` does not cross owners.
- The weekly release runs `cron: '0 14 * * 1'` with `timezone: Europe/Berlin`. A repository may drop the schedule and run it by hand.

## Pins and versions

- Every `uses:` names a full 40-character commit SHA with the version as a comment: `uses: LandinHaus/workflows/.github/workflows/gates.yml@<sha> # v0.1.0`. No tag, no branch.
- The SHA of a release: `gh api repos/LandinHaus/workflows/commits/v0.1.0 --jq .sha`.
- Releases of this repository are immutable; a published tag cannot move.
- Dependabot keeps pins current with a cooldown of 3 days in every ecosystem (`templates/dependabot.yml`). The pins of `LandinHaus/workflows` have their own group, so they arrive as their own pull request.
- `pin-auto-merge.yml` turns on auto-merge for that pull request when it changes nothing but those pins; the ruleset merges it once `check` is green. A pull request that also changes any other dependency waits for the owner.
- `pin-auto-merge.yml` goes only into a repository whose ruleset requires `check`. It calls the GraphQL mutation `enablePullRequestAutoMerge`, not `gh pr merge --auto`, which merges at once when no required check is pending (cli/cli#8792). Without a pending required check GitHub refuses the mutation (`Pull request is in unstable status` or `clean status`), the job fails and nothing merges (observed 2026-11-04 in #26 and #27).
- Accepted risk: a compromised release of `LandinHaus/workflows` reaches every caller without a review, after the 3-day cooldown. Immutable releases, SHA pins, zizmor and the rule that only the owner changes workflow files limit it.
- zizmor's `dependabot-cooldown` audit asks for 7 days. `gates.yml` writes a zizmor config with 3 days when the repository has none; a repository with its own `zizmor.yml` sets `rules.dependabot-cooldown.config.days: 3` there.
- Auto-merge turned on with `GITHUB_TOKEN` merges as `github-actions[bot]`, and GitHub starts no workflow for events caused by that token, so the pin merge itself runs no push workflow on `main`; the next push runs CI and release-please over it, and the weekly run runs CI (expected from GitHub's documentation, not yet observed).
- Manual bumps, which Dependabot does not see: the actionlint image digest (in `gates.yml` and in the `templates` job of `ci.yml`) and the zizmor version (in `gates.yml`).

## Inputs

`gates.yml`:

| Input | Default | Use |
|---|---|---|
| `license-allow-list` | `MIT, MIT-0, Apache-2.0, BSD-2-Clause, BSD-3-Clause, ISC, 0BSD, BlueOak-1.0.0, CC0-1.0, Unlicense, Python-2.0, MPL-2.0, LGPL-2.1-or-later, LGPL-3.0-or-later` | SPDX ids a new dependency may carry. A repository adds GPL or AGPL only on purpose, by passing the full list with them added. CC-BY-4.0 is allowed only per package, for third-party data, through `license-allow-packages`. |
| `license-allow-packages` | empty | comma-separated package URLs ([purl](https://github.com/package-url/purl-spec)) whose license dependency review skips, passed to `allow-dependencies-licenses` of [dependency-review-action](https://github.com/actions/dependency-review-action#configuration-options); for example `pkg:npm/caniuse-lite` |
| `fail-on-severity` | `high` | lowest vulnerability severity that fails dependency review |
| `pr-title-types` | `feat fix perf refactor docs test build ci chore revert style`, one per line | Conventional Commits types a title may use |
| `typos-config` | empty | path to a typos config; empty lets typos find `_typos.toml` |
| `dependency-review` | `true` | dependency review on pull requests; `false` only in a private repository without GitHub Code Security (section Private repositories) |

Dependency review and GitHub Actions: dependency review lists an action version change but finds no license data for it, so an action bump passes the default allow-list without an `allow-dependencies-licenses` exception (observed 2026-11-04 with dependency-review-action v5.0.0).

`codeql.yml`:

| Input | Default | Use |
|---|---|---|
| `languages` | `'["actions"]'` | JSON list of CodeQL languages, for example `'["actions", "javascript-typescript"]'` or `'["python"]'` |
| `build-mode` | `none` | `none`, `autobuild` or `manual` for every language of the call |
| `build-command` | empty | shell command that builds the code when `build-mode` is `manual` |

A repository with compiled code calls `codeql.yml` twice: once with `build-mode: none` for `actions` and the interpreted languages, once with `languages: '["c-cpp"]'`, `build-mode: manual` and its build command. The C and C++ build with PlatformIO (`build-command: pio run`) is unverified: CodeQL's tracing of the PlatformIO cross-compiler has not been tested.

`release-weekly.yml`: input `app-client-id` (empty fails the job), input `release-workflow` (default `release.yml`), secret `app-private-key`.

`publish-npm.yml`:

| Input | Default | Use |
|---|---|---|
| `tag` | required | release tag to check out and publish |
| `node-version` | `24` | Node.js for `setup-node`; trusted publishing needs npm 11.5.1 or later, which Node 24 and later bring (Node 22 ships npm 10); the job fails on an older npm |
| `build-command` | empty | shell command that builds the packages after install; empty runs no build |
| `environment` | empty | GitHub environment the publish job runs in, for example `npm`, so its deployment branch policy limits which branches can publish (section Publishing to npm); empty runs the job in no environment |

`pin-auto-merge.yml`: no inputs.

`ready-auto-merge.yml`: input `app-client-id` (empty fails a pull request run), input `merge-queue` (default `true`; `false` for a repository owned by a user account), secret `app-private-key`.

## Ready auto-merge

`ready-auto-merge.yml` merges a pull request once it is marked ready for review, `check` is green and every conversation is resolved. The release GitHub App turns on auto-merge, so the merge is expected to start the push workflows on the default branch (not yet observed: the App token enabling auto-merge and merging).

- It acts only on the event `ready_for_review`. A pull request opened as ready is not enrolled; convert it to draft and mark it ready again.
- It acts only in a public repository and only on a pull request into the default branch, the branch whose settings it checks.
- It fails when the account that marked the pull request ready has less than write access.
- It skips a release pull request: a head branch starting with `release-please--` (every release-please branch) or the label `autorelease: pending` (the default release-please label), so a custom label or `skip-labeling` does not let one through. `release-weekly.yml` is separate and does merge the release pull request.
- It skips a pull request from a fork and one with the label `hold` at the moment it is marked ready; a re-run reads the same moment. To stop a pull request later, turn off auto-merge on it.
- It pins the head that was marked ready (`expectedHeadOid`): a push between marking ready and the job makes GitHub refuse, and the pull request waits for the owner. Pushes after auto-merge is on keep it on.
- GitHub refuses auto-merge while the required checks already pass (clean or unstable status, observed in #26; the job's own run counts as a pending check). Without a merge queue, in the states clean, unstable and has-hooks the job merges it (squash), pinned to the same head. A failing check that is not required does not hold that merge, as it would not hold auto-merge. With a merge queue the job turns on auto-merge in every state, which adds the pull request to the queue.
- GitHub starts no pull request run while there is a merge conflict, so marking such a pull request ready does nothing. Resolve the conflict, convert it to draft and mark it ready again.
- A pull request whose state changes between the job's query and its mutation fails the job and waits for the owner.
- Auto-merge waits only for what the rules require. A review bot comment that arrives after `check` is green and the conversations are resolved does not hold the merge.
- Every run first checks the merge settings below and turns nothing on when one drifts; the template also runs it every Monday and by hand, so drift shows as a failed run.

Merge settings, set by the owner once per repository, by hand (the job token cannot change settings or rulesets):

1. "Allow auto-merge" on: `gh api -X PATCH repos/<owner>/<repo> -F allow_auto_merge=true`.
2. In the ruleset of the default branch: "Require a pull request before merging" with "Require conversation resolution before merging"; "Require status checks to pass" with `check` (source GitHub Actions); "Require merge queue" with the merge method squash. GitHub offers the merge queue only in a public repository owned by an organization; a repository owned by a user account leaves it out and calls the workflow with `merge-queue: false`.
3. The release App installed, with the variable `RELEASE_APP_CLIENT_ID` and the secret `RELEASE_APP_PRIVATE_KEY` (Checklist, step 4).
4. Once the template is copied, read back: `gh workflow run ready-auto-merge.yml -R <owner>/<repo>`; the job `settings` passes or names each drift.


## Publishing to npm

`publish-npm.yml` publishes with provenance through npm trusted publishing (https://docs.npmjs.com/trusted-publishers): no npm token, no secret. The calling job grants `contents: read` and `id-token: write`, and the called workflow needs both. `templates/release-npm.yml` is a `release.yml` that calls it after release-please created a release.

- Install runs with `--ignore-scripts`, and so does the publish: scripts such as `prepack` do not run, so what a package needs before it is packed belongs in `build-command`. The job runs repository code (install, build) while it holds the OIDC token.
- A `pnpm-lock.yaml` selects pnpm (the version from `packageManager`) and `pnpm publish -r`, which skips every version that is already on npm. Without it the job publishes the single root package with `npm publish` and skips it when its version is already on npm, so a re-run after a failure publishes only what is missing. npm workspaces are not published, and neither are prerelease versions (npm refuses them without a dist-tag).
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
- First publish of a new package: set its trusted publisher before the first release, and publish within 2 days (an unused trusted publisher expires). A publish that fails with an authentication error because the trusted publisher is missing or does not match is fixed by setting it and re-running the failed job of the release run. npm adds a trusted publisher only to a package that exists (https://docs.npmjs.com/cli/v11/commands/npm-trust); a name that is not on npm yet needs its first version from the owner first (`npm stage publish` creates a new package, https://docs.npmjs.com/cli/v11/commands/npm-stage).

## Allowlist

An owner or repository with the Actions policy `selected` and SHA pinning required allows GitHub-owned actions and names:

- `LandinHaus/workflows/.github/workflows/*@*` (one entry for every shared workflow; whether the wildcard matches a workflow path is not yet tested). Needed only by owners other than LandinHaus: a repository of the LandinHaus organization with the `selected` policy already allows workflows of its own owner (run 41813931310).
- the third-party actions used inside the shared workflows: `zizmorcore/zizmor-action@*`, `crate-ci/typos@*`, `amannn/action-semantic-pull-request@*`, `dependabot/fetch-metadata@*`, `pnpm/action-setup@*`
- the third-party actions of the templates the repository uses: `re-actors/alls-green@*`, `googleapis/release-please-action@*`, `ossf/scorecard-action@*`, and `dorny/paths-filter@*` where an area filter runs

## Checklist for a new public repository

1. Set the repository settings by hand, and read each back:
   - merge methods, squash only: `gh api -X PATCH repos/<owner>/<repo> -F allow_squash_merge=true -F allow_merge_commit=false -F allow_rebase_merge=false -F delete_branch_on_merge=true -f squash_merge_commit_title=PR_TITLE -f squash_merge_commit_message=BLANK`, check with `gh api repos/<owner>/<repo> --jq '{allow_squash_merge,allow_merge_commit,allow_rebase_merge,delete_branch_on_merge,squash_merge_commit_title,squash_merge_commit_message}'`
   - Actions policy `selected` with SHA pinning required: `gh api -X PUT repos/<owner>/<repo>/actions/permissions -F enabled=true -f allowed_actions=selected -F sha_pinning_required=true`, check with `gh api repos/<owner>/<repo>/actions/permissions`
   - allowlist (section Allowlist), after the policy: `gh api -X PUT repos/<owner>/<repo>/actions/permissions/selected-actions -F github_owned_allowed=true -f 'patterns_allowed[]=re-actors/alls-green@*'`, one `-f 'patterns_allowed[]=<entry>'` per entry, check with `gh api repos/<owner>/<repo>/actions/permissions/selected-actions`. GitHub answers `409 Conflict` while the repository's policy is not `selected`, so set the policy first.
   - workflow token defaults, read only and no approvals: `gh api -X PUT repos/<owner>/<repo>/actions/permissions/workflow -f default_workflow_permissions=read -F can_approve_pull_request_reviews=false`, check with `gh api repos/<owner>/<repo>/actions/permissions/workflow`
   - fork pull request approval for first-time contributors: `gh api -X PUT repos/<owner>/<repo>/actions/permissions/fork-pr-contributor-approval -f approval_policy=first_time_contributors`, check with `gh api repos/<owner>/<repo>/actions/permissions/fork-pr-contributor-approval --jq .approval_policy`
2. Set the three security fields, and read each back:
   - private vulnerability reporting on: `gh api -X PUT repos/<owner>/<repo>/private-vulnerability-reporting`, check with `gh api repos/<owner>/<repo>/private-vulnerability-reporting`
   - immutable releases on: `gh api -X PUT repos/<owner>/<repo>/immutable-releases`, check with `gh api repos/<owner>/<repo>/immutable-releases`
   - CodeQL default setup off: `gh api -X PATCH repos/<owner>/<repo>/code-scanning/default-setup -f state=not-configured`, check with `gh api repos/<owner>/<repo>/code-scanning/default-setup --jq .state`
3. Copy the templates, except `pin-auto-merge.yml` and `ready-auto-merge.yml`, and set the release SHA (section Pins and versions). Add `_typos.toml` with `[default] locale = "en-us"` for US spelling.
4. A repository that releases: create the environment `release` with deployment branch `main` only, set in it the variable `RELEASE_APP_CLIENT_ID` and the secret `RELEASE_APP_PRIVATE_KEY` of its owner's release GitHub App (the release-please job of `templates/release.yml` and `templates/release-npm.yml` runs in it), and add `release-please-config.json` and `.release-please-manifest.json`.
5. Open the first pull request. Once `check` has reported, add the ruleset of the default branch in the repository's settings (Rules, Rulesets): restrict deletions, block force pushes, require linear history and signed commits, require a pull request with squash as the only merge method and conversation resolution, require the status check `check` (source GitHub Actions) and require code scanning results from CodeQL. Check with `gh api repos/<owner>/<repo>/rules/branches/main --jq '[.[] | {type, parameters}]'`: it lists `deletion`, `non_fast_forward`, `required_linear_history`, `required_signatures`, `pull_request` with `allowed_merge_methods` `["squash"]` and `required_review_thread_resolution` `true`, `required_status_checks` with the context `check` and `integration_id` `15368`, and `code_scanning` with the tool `CodeQL`. Then copy `pin-auto-merge.yml`, set the merge settings (section Ready auto-merge) and copy `ready-auto-merge.yml`.

## Private repositories

Private repositories are set from the same checklist. On GitHub Free a private repository has no rulesets, so CI reports and cannot block a merge, and CodeQL, dependency review and secret scanning do not run. A private repository differs from the templates in two places:

- `ci.yml` calls `gates.yml` with `dependency-review: false` and has no `codeql` job: without GitHub Code Security, dependency review fails its job and the CodeQL upload fails, so `check` would stay red.
- No `pin-auto-merge.yml` or `ready-auto-merge.yml`: without a ruleset there is no required check for auto-merge to wait for.

Each private repository writes this deviation down with its substitute gates:

| Gate | Substitute |
|---|---|
| CodeQL for workflows | actionlint and zizmor |
| CodeQL for Python | ruff with `select = ["ALL"]` and basedpyright `recommended` |
| CodeQL for TypeScript | Oxlint with typed rules as errors and `tsc` strict |
| CodeQL for PHP (not analyzed by CodeQL) | `php -l` and PHPStan |
| Dependency review | Dependabot version updates and alerts, hash-pinned lockfiles |
| Secret scanning | gitleaks over the full history |
| Text | typos |

## What agents must not change

Agent tokens carry no Workflows permission: an agent cannot push a change under `.github/workflows/`, and only the owner changes workflow files and the files they run. Agents do not change rulesets, the Actions policy, the allowlist or repository settings; the owner changes them by the steps of the checklist.

## Product-side tools the gates assume

The gates cover workflows, text, dependencies and titles. Each product repository runs its own build, test, lint and format jobs and lists them in `needs` of `check`:

- pnpm workspaces for JavaScript and TypeScript, without Turborepo; affected-only runs through pnpm's filter or `dorny/paths-filter`
- Oxlint as the linter, with import rules for boundaries and cycles, plus knip
- Biome as the formatter
- Stryker mutation tests weekly in the product repository, never as a pull-request gate
- no hosted code-quality scan as a gate
