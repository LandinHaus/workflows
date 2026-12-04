## Commands

- No build or install. Lint the workflows with `actionlint`, the text with `typos`.
- Changed-files check, before every push: `typos && actionlint`. CI (`.github/workflows/ci.yml`) also runs zizmor, CodeQL, dependency review, the pull request title check and actionlint on each template of `templates/` rewritten to the local workflow paths.
- Never merge the release pull request or push a `v*` tag: a merged release pull request tags the version and creates the GitHub Release that every caller pins (`.github/workflows/release.yml`).

<!-- cedarloom start -->
- Before changing this repository, working on its issues or pull requests, or researching two or more items: load `cl-workflow:workflow` when the cl-workflow plugin is installed, except `/cl-workflow:lite`, whose gate loads it.
- The risk class of a change sets the workflow depth, the review loop and the model; the workflow skill holds the mapping. Repo rules in `AGENTS.md` names what is critical or elevated here beyond the generic classes.
- Open questions go, with your recommendations, where the task brief sends them, else into one issue per task in the issue tracker the project names, else the report. Only while the user allows terminal questions, ask with the question tool (Claude Code: `AskUserQuestion`) instead: one decision per question, related ones in one call.
- Before every push, after your last edit: run the changed-files check that Commands names. Never use `--no-verify`.
- main stays releasable. A red main is fixed before anything else merges.
- Name in one line of the report what you left out as speculative.
- A new dependency needs recent releases and a size that fits, and the pull request names it and why; a few own lines beat one.
- Code your change writes keeps the repository's layers (imports point down, never up), clear module boundaries and interfaces, one source of truth, and names and structure a reader follows without the history. Code that gets a test takes the time, randomness and I/O it uses as parameters.
- Dead code or a structural problem found outside the task becomes, only where the task brief allows issues, an issue whose text holds "maintenance pass", in the tracker the project names unless an open issue there already names it; otherwise a line in the report.
- Tests follow the Tests section of `AGENTS.md`.
- UI code follows the styleguide and tokens that Pointers links: use a token wherever one covers the role.
- Every change considers the targets under Every change considers. Before changing an area with a footgun doc, read that doc.
<!-- cedarloom end -->

## Repo rules

- Callers pin these workflows by full commit SHA of an immutable release. A removed or renamed input, a changed default or a changed permission need is a breaking change (README.md, Versions).
- Agent tokens carry no Workflows permission: only the owner changes files under `.github/workflows/` and the files they run, and the settings of the checklist ([docs/ci-conventions.md](docs/ci-conventions.md), What agents must not change).
- US spelling in identifiers and prose (`_typos.toml`).

## Every change considers

- Every caller: the templates in `templates/` and the repositories that copied them, public and private (docs/ci-conventions.md, Private repositories).

## Pointers

- [README.md](README.md): the workflows and how a repository uses them. [docs/ci-conventions.md](docs/ci-conventions.md): inputs, required check, pins, npm publishing and the checklist for a new repository.
- [docs/agents/bots.md](docs/agents/bots.md): the bots that work this repository's labeled issues.
- Commit subjects and pull request titles follow [Conventional Commits 1.0.0](https://www.conventionalcommits.org/en/v1.0.0/), as the history and the title gate do.
