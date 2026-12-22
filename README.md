<picture>
  <source media="(prefers-color-scheme: dark)" srcset="https://raw.githubusercontent.com/LandinHaus/brand/main/workflows/workflows-dark.svg">
  <img src="https://raw.githubusercontent.com/LandinHaus/brand/main/workflows/workflows-light.svg" width="360" alt="workflows">
</picture>

Shared GitHub Actions workflows that give a repository its pull-request gates, CodeQL scanning, release-please, npm publishing, Pages deploys and automatic merging of its own pin updates. A repository calls them by full commit SHA from an immutable release, so a CI change is made once here and reaches every caller as a Dependabot pull request.

| Workflow | What it does | Caller grants |
|---|---|---|
| `gates.yml` | actionlint and zizmor on the workflows and, with `em-dash-emoji`, em dashes and emojis in tracked text files, dependency review with a license allow-list, Conventional Commits pull request titles, also in a merge group (one job, `static`); optional axe, Lighthouse CI and broken-link gates on the built site; with `pr-body`, the pull request body | `contents: read`, `pull-requests: read` |
| `codeql.yml` | CodeQL advanced setup for a JSON list of languages | `security-events: write`, `contents: read`, `actions: read` |
| `release-please.yml` | release-please with the release GitHub App token: one release pull request, then the tag and the GitHub Release | `contents: write`, `pull-requests: write`, `issues: write` |
| `release-pr.yml` | tells the caller whether a release pull request changes only versions and changelogs, so its heavy jobs can skip ([Release pull requests](docs/ci-conventions.md#release-pull-requests)) | `contents: read` |
| `failure-issue.yml` | keeps one open issue while a workflow's scheduled or release runs fail, and closes it when a later one passes ([Scheduled run failures](docs/ci-conventions.md#scheduled-run-failures)) | `issues: write` |
| `pin-auto-merge.yml` | turns on auto-merge for Dependabot pull requests that change only the pins of this repository by a minor or patch update, with every commit by Dependabot | `contents: write`, `pull-requests: write` |
| `publish-npm.yml` | packs the npm packages of a release tag in one job and publishes them in a second one with provenance through npm trusted publishing, with no npm token; only the second job can publish | `contents: read`, `id-token: write` |
| `actions/finish-release` | composite action after release-please: names the GitHub Release `<repository> v<version>` and rewrites its notes as one flat list | `contents: write` |
| `tsconfig-standard` | the package `@landinhaus/workflows`: fails when a tracked tsconfig, or one a project reference names, is not strict or misses `noUncheckedIndexedAccess`, `noImplicitOverride` or `noFallthroughCasesInSwitch` | none, a dev dependency |
| `pages.yml` | builds the site on pull requests; after each Release run and on a manual run, deploys the newest release at the root and `main` under `/next/` to GitHub Pages | `contents: read`, `pages: write`, `id-token: write` |

## Use

1. Copy the files you need from [`templates/`](templates/) into the repository (`CODEOWNERS` and `dependabot.yml` into `.github/`, `release-please-config.json` into the repository root beside a `.release-please-manifest.json`, the rest into `.github/workflows/`). In `CODEOWNERS`, name the repository's owner.
2. Replace `<release-sha> # <version>` with the commit of the latest release: `gh api repos/LandinHaus/workflows/commits/vX.Y.Z --jq .sha`.
3. Follow the checklist in [docs/ci-conventions.md](docs/ci-conventions.md): the release App, the Pages source, and the repository's entry in `settings/github.yml`, whose merge applies its settings, allowlist and rulesets.

A repository that publishes to npm copies `release-npm.yml` as its `release.yml` instead of `release.yml`. A package that is not on npm yet turns the publish job red, after every other package is published, until the owner publishes its first version by hand; the next release needs its trusted publisher ([Publishing to npm](docs/ci-conventions.md#publishing-to-npm)).

A repository with a Pages site copies `pages.yml` and needs the Pages source "GitHub Actions" ([Publishing to Pages](docs/ci-conventions.md#publishing-to-pages)).

The pull request and issue templates of every owner come from [`templates/community/`](templates/community/), synced into each `<owner>/.github` by `scripts/sync-community.sh` ([Community templates](docs/ci-conventions.md#community-templates)).

Inputs, defaults and the rules a caller follows are in [docs/ci-conventions.md](docs/ci-conventions.md).

## Versions

Releases follow semantic versioning and are immutable. A removed or renamed input, a changed default or a changed permission need is a breaking change. Callers pin by full commit SHA with the version as a comment; there is no floating major tag.

## Dev container

This repository ships a dev container under `.devcontainer/` with pinned versions of Node.js 24, `actionlint`, `zizmor`, `shellcheck`, `jq`, `yq`, `git` and `python3`. Podman runs it. Start it with the [devcontainer CLI](https://github.com/devcontainers/cli):

```sh
devcontainer up --workspace-folder . --docker-path podman --docker-compose-path podman-compose
```

Run the local checks inside the container (`zizmor` uses the 3-day Dependabot cooldown config that `gates.yml` writes; `--offline` skips the online audits CI runs):

```sh
actionlint -color
printf 'rules:\n  dependabot-cooldown:\n    config:\n      days: 3\n' > /tmp/zizmor.yml
zizmor --offline --config /tmp/zizmor.yml .
bash test/em-dash-emoji/run.sh
bash test/finish-release/run.sh
bash test/sync-template-pins/run.sh
bash test/release-pr/run.sh
bash test/publish-npm/run.sh
```

The container mounts the checkout. It mounts the checkout's `.git` and the shared git directory read-only, so it cannot change their hooks or config. Commits run on the host.

Host tools still run some files the container can change. Review its changes to `.devcontainer/`, hook configs, install scripts and `.vscode/` before you commit or start the container again. Host git run in a subfolder uses a `.git` the container planted there. Check that `find . -mindepth 2 -name .git` prints nothing.

The devcontainer CLI forwards no credentials into the container. VS Code Dev Containers forwards the host's git and Docker credentials, copies its `.gitconfig` and mounts its Wayland socket. Turn this off in your VS Code user settings:

```json
{
  "dev.containers.gitCredentialHelperConfigLocation": "none",
  "dev.containers.dockerCredentialHelper": false,
  "dev.containers.copyGitConfig": false,
  "dev.containers.mountWaylandSocket": false,
  "dev.containers.forwardWSLServices": false
}
```

VS Code also forwards the host's SSH agent, found through `SSH_AUTH_SOCK` or the Windows OpenSSH agent, and its X11 display. No setting turns these off. Use the devcontainer CLI for a container without them.

## License

See [LICENSE](LICENSE).
