#!/usr/bin/env bash
# settings.sh: compares the GitHub settings of settings/github.yml with the live settings of its organizations and
# repositories (docs/ci-conventions.md, Settings as code).
#
# Usage: settings.sh plan [owner/repo|owner ...]   prints each difference and changes nothing
#        settings.sh apply [owner/repo|owner ...]  sets each difference and reads it back
#        settings.sh --self-test                   checks the file and the comparisons offline
#
# Each check reads the live value, compares it with the desired one, and prints `ok`, `change` (with now and want),
# or `owner` for a setting only the owner can change. The last line counts them: `changes: N, owner steps: N,
# errors: N`. A value it cannot read is an error, never a change. Exit 1 on any error, else 0.
#
# Tokens: GH_TOKEN_<owner> (non-alphanumerics as `_`, for example GH_TOKEN_eikelandin) for each owner, else GH_TOKEN,
# else the gh login.
set -euo pipefail
set -f # allowlist entries hold `*`; never expand them against files

for c in gh jq yq; do command -v "$c" >/dev/null || { echo "settings.sh needs $c" >&2; exit 2; }; done
FILE=${SETTINGS_FILE:-$(cd "$(dirname "$0")/.." && pwd)/settings/github.yml}
STATE=$(yq -o=json '.' "$FILE")
# Names go into API paths: only plain owner and owner/repository names.
jq -e '(.orgs // {} | keys | all(test("^[A-Za-z0-9-]+$")))
  and ([.repos, .fork_policy_only // {} | keys[]] | all(test("^[A-Za-z0-9-]+/[A-Za-z0-9._-]+$") and (test("/[.]+$") | not)))' <<<"$STATE" >/dev/null ||
  { echo "settings.sh: $FILE names an owner or repository that is not a plain GitHub name" >&2; exit 2; }

MODE="" OWNER="" SCOPE="" CHANGES=0 OWNER_STEPS=0 ERRORS=0 NOTES=0
# in_scope <owner|owner/repo>: the run covers it (no arguments cover everything; an owner covers its repositories).
in_scope() { local a; [ -z "$SCOPE" ] && return 0; for a in $SCOPE; do case $1 in "$a" | "$a"/*) return 0 ;; esac; done; return 1; }
say() { printf '%s\n' "$*"; }
err() { say "  ERROR  $*"; ERRORS=$((ERRORS + 1)); }
# note: a fact that is neither a change nor an error; the workflow's report and summary keep only their count.
note() { say "  note   $*"; NOTES=$((NOTES + 1)); }

# api: gh api with the token of the owner being checked.
api() {
  local var="GH_TOKEN_${OWNER//[^A-Za-z0-9]/_}"
  if [ -n "${!var:-}" ]; then GH_TOKEN=${!var} gh api "$@"; else gh api "$@"; fi
}

# api_body <method> <path> <JSON>: a write with a JSON body.
api_body() { api -X "$1" "$2" --input - <<<"$3"; }

# read_json <path> <jq filter>: the filter's value as sorted compact JSON, or "unreadable".
read_json() {
  local out
  out=$(api "$1" --jq "($2) | tojson" 2>/dev/null) && out=$(jq -cS . <<<"$out" 2>/dev/null) && [ -n "$out" ] || out='"unreadable"'
  printf '%s' "$out"
}
# read_repo <repo> <jq filter>: the repository settings by their REST names, read through GraphQL: REST shows the merge
# settings only to a token with contents write (docs: Get a repository), and the plan token only reads.
REPO_FIELDS='{"allow_auto_merge":"autoMergeAllowed","allow_merge_commit":"mergeCommitAllowed","allow_rebase_merge":"rebaseMergeAllowed",
  "allow_squash_merge":"squashMergeAllowed","delete_branch_on_merge":"deleteBranchOnMerge","has_issues":"hasIssuesEnabled",
  "has_projects":"hasProjectsEnabled","has_wiki":"hasWikiEnabled","squash_merge_commit_message":"squashMergeCommitMessage",
  "squash_merge_commit_title":"squashMergeCommitTitle"}'
read_repo() {
  local out query
  query="query(\$o: String!, \$n: String!) { repository(owner: \$o, name: \$n) { $(jq -r '[.[]] | join(" ")' <<<"$REPO_FIELDS") } }"
  out=$(api graphql -f query="$query" -f o="${1%%/*}" -f n="${1#*/}" \
    --jq "(.data.repository as \$x | $REPO_FIELDS | map_values(\$x[.]) | $2) | tojson" 2>/dev/null) &&
    out=$(jq -cS . <<<"$out" 2>/dev/null) && [ -n "$out" ] || out='"unreadable"'
  printf '%s' "$out"
}
# read_flag <path>: true when GET answers 2xx, false on 404, else "unreadable" (endpoints that answer 204 or 404).
read_flag() {
  local out
  if out=$(api "$1" 2>&1); then echo true; else case $out in *"HTTP 404"*) echo false ;; *) echo '"unreadable"' ;; esac; fi
}

# settle <scope> <label> <have> <want> <reread command> -- <apply command...>: compares; apply mode applies and reads
# back with the reread command (evaluated with eval so it can call read_json again).
settle() {
  local scope=$1 label=$2 have want reread=$5; have=$3; want=$(jq -cS . <<<"$4"); shift 6
  if [ "$have" = '"unreadable"' ]; then err "$scope: $label: cannot read it"; return 0; fi
  if [ "$have" = "$want" ]; then say "  ok     $label"; return 0; fi
  CHANGES=$((CHANGES + 1))
  say "  change $label"; say "         now:  $have"; say "         want: $want"
  [ "$MODE" = apply ] || return 0
  "$@" >/dev/null || { err "$scope: $label: apply failed"; return 0; }
  have=$(eval "$reread")
  if [ "$have" = "$want" ]; then say "         read back: ok"; else err "$scope: $label: read back $have"; fi
}
# ensure <scope> <label> <GET path> <jq filter> <want> <apply command...>: settle on one GET.
ensure() {
  local scope=$1 label=$2 path=$3 filter=$4 want=$5; shift 5
  settle "$scope" "$label" "$(read_json "$path" "$filter")" "$want" "read_json $(printf %q "$path") $(printf %q "$filter")" -- "$@"
}
# ensure_flag <scope> <label> <path> <true|false>: a setting that is on when GET answers 2xx; PUT turns it on, DELETE off.
ensure_flag() {
  local m=DELETE; [ "$4" = true ] && m=PUT
  settle "$1" "$2" "$(read_flag "$3")" "$4" "read_flag $(printf %q "$3")" -- api -X "$m" "$3"
}
# ensure_enabled <scope> <label> <path> <true|false>: a setting GET reports as .enabled; PUT turns it on, DELETE off.
ensure_enabled() {
  local m=DELETE; [ "$4" = true ] && m=PUT
  ensure "$1" "$2" "$3" '.enabled' "$4" api -X "$m" "$3"
}

# repo_want <repo>: the desired settings of a repository, defaults overridden by its entry; allowlists add, and a ruleset
# the entry sets to null is left out, as is the merge_queue rule outside the organizations (GitHub has no queue there).
repo_want() {
  jq -c --arg r "$1" '.defaults as $d | .repos[$r] as $o | (.orgs | has($r | split("/")[0])) as $org | if $o == null then error("\($r) is not in repos") else
    ($d * ($o | del(.allowlist))) + {allowlist: (($d.allowlist + ($o.allowlist // [])) | unique)}
    | .rulesets |= with_entries(select(.value != null))
    | if $org then . else .rulesets[].rules |= map(select(.type != "merge_queue")) end end' <<<"$STATE"
}
# org_allowlist <org>: the union of the allowlists of the organization's repositories.
org_allowlist() {
  jq -c --arg o "$1" '.defaults.allowlist + [.repos | to_entries[] | select(.key | startswith($o + "/")) | (.value.allowlist // [])[]]
    | unique' <<<"$STATE"
}

POLICY='{enabled,allowed_actions,sha_pinning_required}'
ALLOWED='{github_owned_allowed,verified_allowed,patterns_allowed:(.patterns_allowed|sort)}'
# actions_policy <scope> <API base> <policy want> <allowlist JSON>: the Actions policy and its allowlist after one
# answer. GitHub answers 409 to the allowlist while the policy is not `selected`, so the policy goes first; if the
# allowlist then fails, the policy read before is put back, so nothing is left on `selected` without its allowlist.
actions_policy() {
  local scope=$1 base=$2 wantp filter=$POLICY before have want
  wantp=$(jq -cS . <<<"$3")
  [ "${base%%/*}" = orgs ] && filter='{enabled_repositories,allowed_actions,sha_pinning_required}'
  want=$(jq -cS '{github_owned_allowed:true,verified_allowed:false,patterns_allowed:sort}' <<<"$4")
  before=$(read_json "$base/actions/permissions" "$filter")
  [ "$before" = '"unreadable"' ] && { err "$scope: Actions policy: cannot read it"; return 0; }
  have=null
  [ "$(jq -r .allowed_actions <<<"$before")" = selected ] && have=$(read_json "$base/actions/permissions/selected-actions" "$ALLOWED")
  [ "$have" = '"unreadable"' ] && { err "$scope: allowlist: cannot read it"; return 0; }
  if [ "$before" = "$wantp" ] && [ "$have" = "$want" ]; then say "  ok     Actions policy and allowlist"; return 0; fi
  CHANGES=$((CHANGES + 1))
  say "  change Actions policy and allowlist"
  [ "$before" = "$wantp" ] || { say "         policy now:  $before"; say "         policy want: $wantp"; }
  say "         allowlist adds: $(jq -nr --argjson h "$have" --argjson w "$want" '($w.patterns_allowed - ($h.patterns_allowed // [])) | join(" ") | if . == "" then "none" else . end')"
  say "         allowlist removes: $(jq -nr --argjson h "$have" --argjson w "$want" '(($h.patterns_allowed // []) - $w.patterns_allowed) | join(" ") | if . == "" then "none" else . end')"
  [ "$MODE" = apply ] || return 0
  api_body PUT "$base/actions/permissions" "$wantp" >/dev/null || { err "$scope: Actions policy: apply failed"; return 0; }
  if ! api_body PUT "$base/actions/permissions/selected-actions" "$want" >/dev/null ||
    [ "$(read_json "$base/actions/permissions/selected-actions" "$ALLOWED")" != "$want" ]; then
    api_body PUT "$base/actions/permissions" "$(jq -c 'with_entries(select(.value != null))' <<<"$before")" >/dev/null || true
    err "$scope: allowlist not set; policy put back to $(read_json "$base/actions/permissions" "$filter")"
    return 0
  fi
  if [ "$(read_json "$base/actions/permissions" "$filter")" = "$wantp" ]; then say "         read back: ok"
  else err "$scope: Actions policy read back $(read_json "$base/actions/permissions" "$filter")"; fi
}

# org_gate <repo>: 0 while the repository's organization is on `selected`; 1 in a plan that also plans the organization
# (its change shows above); else 2 with an error, since the repository would read an allowlist nobody set.
org_gate() {
  local o=${1%%/*} have
  have=$(read_json "orgs/$o/actions/permissions" '.allowed_actions')
  [ "$have" = '"selected"' ] && return 0
  [ "$MODE" = plan ] && [ "$have" != '"unreadable"' ] && in_scope "$o" && return 1
  err "$1: Actions policy: the organization's policy is $have, not selected; plan or apply the organization first"
  return 2
}
# allowlist_covered <repo> <allowlist JSON>: the allowlist the repository reads (its organization's) allows GitHub-owned
# actions, not every verified creator, and holds every entry; else an error, since that CI would fail with "not allowed"
# or the list is wider than the file.
allowlist_covered() {
  local have missing
  have=$(read_json "repos/$1/actions/permissions/selected-actions" "$ALLOWED")
  [ "$have" = '"unreadable"' ] && { err "$1: allowlist: cannot read it"; return 0; }
  missing=$(jq -nr --argjson h "$have" --argjson w "$2" '($w - ($h.patterns_allowed // []))
    + (if $h.github_owned_allowed == true then [] else ["GitHub-owned actions"] end)
    + (if $h.verified_allowed == false then [] else ["(verified creators are allowed)"] end) | join(" ")')
  if [ -z "$missing" ]; then say "  ok     allowlist (set by the organization)"; else err "$1: the organization allowlist lacks $missing"; fi
}

# desired_rules <ruleset want> <required checks JSON>: stdin the live ruleset (or {}), stdout the rules it must hold:
# its rules of other types, then each wanted rule with the live parameters overlaid by the wanted ones. The
# required_status_checks rule gets the required checks (source GitHub Actions, 15368).
desired_rules() {
  jq -c --argjson w "$1" --argjson req "$2" '
    (.rules // []) as $r | ($w.rules | map(.type)) as $types
    | [$r[] | select(.type | IN($types[]) | not)]
      + [$w.rules[] | . as $x
         | ([$r[] | select(.type == $x.type)][0] // {type: $x.type}) as $live
         | if ($x.parameters // null) == null and ($live.parameters // null) == null then {type: $x.type}
           else {type: $x.type, parameters: (($live.parameters // {}) * ($x.parameters // {}))} end
         | if .type == "required_status_checks"
           then .parameters.required_status_checks = [$req[] | {context: ., integration_id: 15368}] else . end]'
}
# rules_match <want rules> <got rules>: the same rule types, and each parameter asked for has the asked value (GitHub
# may add parameters with their defaults).
rules_match() {
  jq -e -n --argjson w "$1" --argjson g "$2" '
    ([$w[].type] | sort) == ([$g[].type] | sort)
    and ($w | all(. as $x | $g | any(.type == $x.type
         and ((.parameters // {}) as $gp | ($x.parameters // {}) | to_entries | all(.value == $gp[.key])))))' >/dev/null
}
# describe_rules <rules>: one compact line per rule, sorted, to show a ruleset difference.
describe_rules() { jq -c 'sort_by(.type)[]' <<<"$1" | sed 's/^/           /'; }

# scope_of <default branch>: stdin a ruleset (or {}), stdout what it covers and who bypasses it, comparable with the
# file's: the include list with refs/heads/<default branch> read as ~DEFAULT_BRANCH, sorted.
scope_of() {
  jq -cS --arg db "refs/heads/$1" '{enforcement, target, bypass_actors: (.bypass_actors // [] | sort_by(.actor_type, .actor_id)),
    include: (.conditions.ref_name.include // [] | map(if . == $db then "~DEFAULT_BRANCH" else . end) | sort),
    exclude: (.conditions.ref_name.exclude // [] | sort)}'
}
# bypass_count <repo> <ruleset id>: how many bypass actors the ruleset has, or "unreadable". GraphQL counts them for a
# token that only reads, though it shows none of them.
bypass_count() {
  local out
  # shellcheck disable=SC2016 # GraphQL variables, not the shell's
  out=$(api graphql --jq '.data.repository.ruleset.bypassActors.totalCount' -F id="$2" -f o="${1%%/*}" -f n="${1#*/}" \
    -f query='query($o: String!, $n: String!, $id: Int!) { repository(owner: $o, name: $n) { ruleset(databaseId: $id) { bypassActors { totalCount } } } }' 2>/dev/null) &&
    [[ $out =~ ^[0-9]+$ ]] || out=unreadable
  printf '%s' "$out"
}
# ruleset <repo> <name> <ruleset want> <required checks JSON>: the repository's ruleset of that name is active, covers
# the file's refs with the file's bypass actors (none by default), and holds desired_rules. GitHub leaves bypass_actors
# out for a token without write access (the plan App): then their number is compared, a note says so where the file
# names some, and apply writes nothing.
ruleset() {
  local r=$1 name=$2 w=$3 req=$4 id cur want got db scope wscope body resp count hidden=""
  # shellcheck disable=SC2015 # either read failing is the same error
  db=$(api "repos/$r" --jq .default_branch 2>/dev/null) &&
    id=$(api "repos/$r/rulesets?includes_parents=false&per_page=100" --jq ".[] | select(.source_type == \"Repository\" and .name == $(jq -Rn --arg n "$name" '$n')) | .id" 2>/dev/null) ||
    { err "$r: ruleset '$name': cannot read it"; return 0; }
  id=${id%%$'\n'*}
  if [ -n "$id" ]; then cur=$(api "repos/$r/rulesets/$id" 2>/dev/null) || { err "$r: ruleset '$name': cannot read it"; return 0; }
  else cur='{}'; fi
  want=$(desired_rules "$w" "$req" <<<"$cur")
  got=$(jq -c '.rules // []' <<<"$cur")
  scope=$(scope_of "$db" <<<"$cur")
  wscope=$(jq -c '{enforcement: "active", target, bypass_actors: (.bypass_actors // []), conditions: {ref_name: {include, exclude: []}}}' <<<"$w" | scope_of "$db")
  if [ -n "$id" ] && ! jq -e 'has("bypass_actors")' <<<"$cur" >/dev/null; then
    hidden=1; count=$(bypass_count "$r" "$id")
    [ "$count" != unreadable ] || { err "$r: ruleset '$name': cannot count its bypass actors"; return 0; }
    scope=$(jq -cS --argjson c "$count" '.bypass_actors = $c' <<<"$scope"); wscope=$(jq -cS '.bypass_actors |= length' <<<"$wscope")
    # shortcut: the count misses one actor swapped for another; the next apply, or a plan with the owner's login, sees it
    [ "$(jq .bypass_actors <<<"$wscope")" = 0 ] || note "ruleset '$name': bypass actors compared by number only, this token cannot read who they are"
  fi
  if [ "$scope" = "$wscope" ] && rules_match "$want" "$got"; then say "  ok     ruleset '$name'"; return 0; fi
  CHANGES=$((CHANGES + 1))
  say "  change ruleset '$name' ${id:-(new)}"
  [ "$scope" = "$wscope" ] || { say "         scope now:  $scope"; say "         scope want: $wscope"; }
  rules_match "$want" "$got" || { say "         rules now:"; describe_rules "$got"; say "         rules want:"; describe_rules "$want"; }
  [ "$MODE" = apply ] || return 0
  # a write would replace bypass actors nobody could compare; the apply App, with write access, reads them
  [ -z "$hidden" ] || { err "$r: ruleset '$name': bypass actors not readable with this token; not applied"; return 0; }
  body=$(jq -nc --arg n "$name" --argjson w "$w" --argjson rules "$want" '{name: $n, target: $w.target, enforcement: "active",
    conditions: {ref_name: {include: $w.include, exclude: []}}, bypass_actors: ($w.bypass_actors // []), rules: $rules}')
  if [ -n "$id" ]; then resp=$(api_body PUT "repos/$r/rulesets/$id" "$body") || { err "$r: ruleset '$name': apply failed"; return 0; }
  else resp=$(api_body POST "repos/$r/rulesets" "$body") || { err "$r: ruleset '$name': apply failed"; return 0; }; fi
  id=$(jq -r .id <<<"$resp")
  cur=$(api "repos/$r/rulesets/$id" 2>/dev/null) || cur='{}'
  if [ "$(scope_of "$db" <<<"$cur")" = "$wscope" ] && rules_match "$want" "$(jq -c '.rules // []' <<<"$cur")"; then say "         read back: ok (ruleset $id)"
  else err "$r: ruleset '$name' ($id): read back differs"; fi
}

# environment <repo> <name> <policies JSON>: the environment exists and deploys only from the listed branches
# (`tag:<pattern>` for a tag); policies not listed are removed.
POLICIES='[.branch_policies[] | (if .type == "tag" then "tag:" else "" end) + .name] | sort'
environment() {
  local path; path="repos/$1/environments/$(jq -rn --arg e "$2" '$e | @uri')"
  settle "$1" "environment $2: deployment branches $3" "$(env_state "$path")" "$(jq -c '{policies: sort}' <<<"$3")" \
    "env_state $(printf %q "$path")" -- environment_apply "$path" "$3"
}
# env_state <path>: {"policies": [...]} for custom deployment branch policies, else what the environment allows.
env_state() {
  local p
  case $(read_flag "$1") in false) echo '{"policies":"no environment"}'; return ;; true) ;; *) echo '"unreadable"'; return ;; esac
  p=$(read_json "$1" '.deployment_branch_policy | if . == null then "every branch" elif .custom_branch_policies then true else "protected branches" end')
  [ "$p" = true ] && p=$(read_json "$1/deployment-branch-policies?per_page=100" "$POLICIES")
  if [ "$p" = '"unreadable"' ]; then echo "$p"; else jq -cS '{policies: .}' <<<"$p"; fi
}
environment_apply() {
  local path=$1 p id
  api_body PUT "$path" '{"deployment_branch_policy":{"protected_branches":false,"custom_branch_policies":true}}' >/dev/null || return 1
  for p in $(jq -r '.[]' <<<"$2"); do
    if ! api "$path/deployment-branch-policies?per_page=100" --jq "$POLICIES" | jq -e --arg p "$p" 'index($p)' >/dev/null; then
      case $p in tag:*) api -X POST "$path/deployment-branch-policies" -f name="${p#tag:}" -f type=tag >/dev/null || return 1 ;;
        *) api -X POST "$path/deployment-branch-policies" -f name="$p" -f type=branch >/dev/null || return 1 ;; esac
    fi
  done
  for id in $(api "$path/deployment-branch-policies?per_page=100" --jq '.branch_policies[] | "\(.id)\t\(if .type == "tag" then "tag:" else "" end)\(.name)"' |
    jq -Rr --argjson w "$2" 'split("\t") | select(.[1] as $n | $w | index($n) | not) | .[0]'); do
    api -X DELETE "$path/deployment-branch-policies/$id" >/dev/null || return 1
  done
}

# fork_policy <repo> <private: true|false> <want settings JSON> [name in messages]: who waits for approval before a fork
# pull request's workflows run. A public repository: fork_approval (GitHub answers 422 to the private policy). A private
# one: private_fork_prs (GitHub answers 422 to fork_approval).
PRIVATE_FORK='{run_workflows_from_fork_pull_requests,send_write_tokens_to_workflows,send_secrets_and_variables,require_approval_for_fork_pr_workflows}'
# quiet <command...>: the command without its stderr, which could name a private repository in the public log, unless
# the run shows private names anyway (show_private).
quiet() { if show_private; then "$@"; else "$@" 2>/dev/null; fi; }
fork_policy() {
  local path who=${4:-$1}
  if [ "$2" = true ]; then
    path="repos/$1/actions/permissions/fork-pr-workflows-private-repos"
    ensure "$who" "fork pull request workflows (private repository)" "$path" "$PRIVATE_FORK" "$(jq -c .private_fork_prs <<<"$3")" \
      quiet api_body PUT "$path" "$(jq -c .private_fork_prs <<<"$3")"
  else
    path="repos/$1/actions/permissions/fork-pr-contributor-approval"
    ensure "$who" "fork pull request approval" "$path" '.approval_policy' "$(jq -c .fork_approval <<<"$3")" \
      api -X PUT "$path" -f approval_policy="$(jq -r .fork_approval <<<"$3")"
  fi
}
# fork_floor <private: true|false> <live policy JSON>: 0 when no outside contributor's fork pull request runs a workflow
# unapproved: a public repository asks approval of every outside contributor, a private one runs no fork pull request
# workflows or asks approval for each, without a write token or secrets.
fork_floor() {
  if [ "$1" = true ]; then
    jq -e '.run_workflows_from_fork_pull_requests == false or (.require_approval_for_fork_pr_workflows == true
      and .send_write_tokens_to_workflows == false and .send_secrets_and_variables == false)' <<<"$2" >/dev/null
  else [ "$2" = '"all_external_contributors"' ]; fi
}

check_repo() {
  local r=$1 w keys
  # a repository made private: sweep reports it by its number and gives it the private policy; a run of this repository
  # alone reports it here. No line names it, the header included, unless private names show. An archived repository is
  # read-only: no setting of it can change.
  case $(read_json "repos/$r" 'if .private then true elif .archived then "archived" else .private end') in
    false) say "-- $r" ;;
    '"archived"')
      OWNER_STEPS=$((OWNER_STEPS + 1)); say "-- $r"; say "  owner  $r: archived, skipped: remove it from settings/github.yml"
      return 0 ;;
    true)
      in_scope "${r%%/*}" && return 0
      OWNER_STEPS=$((OWNER_STEPS + 1))
      if show_private; then say "  owner  $r: a managed repository is now private: remove it from settings/github.yml"; else say "  owner  a managed repository is now private: remove it from settings/github.yml"; fi
      return 0 ;;
    *) say "-- $r"; err "$r: visibility: cannot read it"; return 0 ;;
  esac
  w=$(repo_want "$r")
  keys=$(jq -r '.repo | keys | join(",")' <<<"$w")
  settle "$r" "repository settings" "$(read_repo "$r" "{$keys}")" "$(jq -c .repo <<<"$w")" \
    "read_repo $(printf %q "$r") $(printf %q "{$keys}")" -- api_body PATCH "repos/$r" "$(jq -c .repo <<<"$w")"
  ensure_flag "$r" "Dependabot alerts" "repos/$r/vulnerability-alerts" "$(jq -r .vulnerability_alerts <<<"$w")"
  keys=$(jq -r '.security_and_analysis | keys | map("\(.): .security_and_analysis.\(.).status") | join(",")' <<<"$w")
  ensure "$r" "security and analysis" "repos/$r" "{$keys}" "$(jq -c '.security_and_analysis' <<<"$w")" \
    api_body PATCH "repos/$r" "$(jq -c '{security_and_analysis: (.security_and_analysis | map_values({status: .}))}' <<<"$w")"
  ensure_enabled "$r" "private vulnerability reporting" "repos/$r/private-vulnerability-reporting" "$(jq -r .private_vulnerability_reporting <<<"$w")"
  ensure_enabled "$r" "immutable releases" "repos/$r/immutable-releases" "$(jq -r .immutable_releases <<<"$w")"
  ensure "$r" "CodeQL default setup" "repos/$r/code-scanning/default-setup" '.state' "$(jq -c .codeql_default_setup <<<"$w")" \
    api -X PATCH "repos/$r/code-scanning/default-setup" -f state="$(jq -r .codeql_default_setup <<<"$w")"
  ensure "$r" "workflow token" "repos/$r/actions/permissions/workflow" '{default_workflow_permissions,can_approve_pull_request_reviews}' \
    "$(jq -c .workflow_token <<<"$w")" api_body PUT "repos/$r/actions/permissions/workflow" "$(jq -c .workflow_token <<<"$w")"
  fork_policy "$r" false "$w"
  if jq -e --arg o "${r%%/*}" '.orgs | has($o)' <<<"$STATE" >/dev/null; then
    # Under the organization's `selected` policy GitHub answers 409 to a repository allowlist ("already set at the
    # organization"), and the repository reads the organization's list: check that it covers the repository's entries.
    local gate=0
    org_gate "$r" || gate=$?
    if [ "$gate" -lt 2 ]; then
      ensure "$r" "Actions policy" "repos/$r/actions/permissions" "$POLICY" "$(jq -c .actions <<<"$w")" \
        api_body PUT "repos/$r/actions/permissions" "$(jq -c .actions <<<"$w")"
    fi
    if [ "$gate" -eq 0 ]; then allowlist_covered "$r" "$(jq -c .allowlist <<<"$w")"
    elif [ "$gate" -eq 1 ]; then say "  wait   allowlist: the organization's, checked once its policy is selected"; fi
  else
    actions_policy "$r" "repos/$r" "$(jq -c .actions <<<"$w")" "$(jq -c .allowlist <<<"$w")"
  fi
  local name # names hold spaces: read them from fd 3, so nothing in the loop reads its input
  while IFS= read -r name <&3; do
    ruleset "$r" "$name" "$(jq -c --arg n "$name" '.rulesets[$n]' <<<"$w")" "$(jq -c .required_checks <<<"$w")"
  done 3< <(jq -r '.rulesets | keys[]' <<<"$w")
  while IFS= read -r name <&3; do
    environment "$r" "$name" "$(jq -c --arg e "$name" '.environments[$e]' <<<"$w")"
  done 3< <(jq -r '.environments // {} | keys[]' <<<"$w")
  local out
  out=$(read_json "repos/$r/collaborators?affiliation=outside&per_page=100" '[.[].login] | sort')
  [ "$out" = '"unreadable"' ] && { err "$r: outside collaborators: cannot read them"; return 0; }
  if [ "$out" = '[]' ]; then say "  ok     no outside collaborators"
  else OWNER_STEPS=$((OWNER_STEPS + 1)); say "  owner  outside collaborators $out: the owner removes them"; fi
}

check_org() {
  local o=$1 w have
  w=$(jq -c --arg o "$o" '.org_defaults * (.orgs[$o] // {})' <<<"$STATE")
  actions_policy "$o" "orgs/$o" '{"enabled_repositories":"all","allowed_actions":"selected","sha_pinning_required":true}' "$(org_allowlist "$o")"
  ensure "$o" "workflow token" "orgs/$o/actions/permissions/workflow" '{default_workflow_permissions,can_approve_pull_request_reviews}' \
    "$(jq -c .workflow_token <<<"$w")" api_body PUT "orgs/$o/actions/permissions/workflow" "$(jq -c .workflow_token <<<"$w")"
  ensure "$o" "fork pull request approval" "orgs/$o/actions/permissions/fork-pr-contributor-approval" '.approval_policy' \
    "$(jq -c .fork_approval <<<"$w")" api -X PUT "orgs/$o/actions/permissions/fork-pr-contributor-approval" -f approval_policy="$(jq -r .fork_approval <<<"$w")"
  ensure "$o" "fork pull request workflows (private repositories)" "orgs/$o/actions/permissions/fork-pr-workflows-private-repos" "$PRIVATE_FORK" \
    "$(jq -c .private_fork_prs <<<"$w")" api_body PUT "orgs/$o/actions/permissions/fork-pr-workflows-private-repos" "$(jq -c .private_fork_prs <<<"$w")"
  ensure "$o" "immutable releases" "orgs/$o/settings/immutable-releases" '.enforced_repositories' "$(jq -c .immutable_releases <<<"$w")" \
    api -X PUT "orgs/$o/settings/immutable-releases" -f enforced_repositories="$(jq -r .immutable_releases <<<"$w")"
  # Read only: the owner changes 2FA and members (GitHub's API cannot require 2FA).
  have=$(read_json "orgs/$o" '.two_factor_requirement_enabled')
  if [ "$have" = '"unreadable"' ] || [ "$have" = null ]; then err "$o: 2FA requirement: cannot read it"
  elif [ "$have" = "$(jq -c .two_factor_requirement_enabled <<<"$w")" ]; then say "  ok     2FA required"
  else OWNER_STEPS=$((OWNER_STEPS + 1)); say "  owner  2FA required: now $have; the owner turns it on (Settings, Authentication security)"; fi
  have=$(read_json "orgs/$o/members?per_page=100" '[.[].login] | sort')
  if [ "$have" = '"unreadable"' ]; then err "$o: members: cannot read them"
  elif [ "$have" = "$(jq -cS '.members | sort' <<<"$w")" ]; then say "  ok     members $have"
  else OWNER_STEPS=$((OWNER_STEPS + 1)); say "  owner  members: now $have, settings name $(jq -c .members <<<"$w")"; fi
  have=$(read_json "orgs/$o/outside_collaborators?per_page=100" '[.[].login] | sort')
  if [ "$have" = '"unreadable"' ]; then err "$o: outside collaborators: cannot read them"
  elif [ "$have" = '[]' ]; then say "  ok     no outside collaborators"
  else OWNER_STEPS=$((OWNER_STEPS + 1)); say "  owner  outside collaborators $have: the owner removes them"; fi
}

# private_name <repo> <position> <count>: how a private repository appears. This repository, its runs and its drift issue
# are public, and a hash of a name can be reversed by guessing, so only its position in the owner's list shows. The
# owner sees names with SETTINGS_SHOW_PRIVATE=1 in a local run, never in GitHub Actions. Positions follow the repository
# id, the order of creation, so they hold from run to run and a new repository comes last.
show_private() { [ "${SETTINGS_SHOW_PRIVATE:-}" = 1 ] && [ -z "${GITHUB_ACTIONS:-}" ]; }
private_name() {
  if show_private; then printf '%s' "$1"; else printf 'private repository %s of %s' "$2" "$3"; fi
}

# sweep <owner>: every repository of the owner but archived ones, private ones and forks included, so a new repository
# cannot slip through. A private one, also one under repos, gets defaults.private_fork_prs and appears only by position
# (private_name). An archived repository is skipped, with a note for one of fork_policy_only. A repository of
# fork_policy_only gets its fork pull request policy (check_repo sets that of one of repos). Every other public one is an
# owner step, and an error when outside contributors' fork pull requests run its workflows unapproved (fork_floor). A
# repository of fork_policy_only that the list lacks is an error.
sweep() {
  local o=$1 list r id private archived want have sel missing=() privates=() seen=" " n=0
  # names are plain (checked at the top), so the owner can go into the filter
  sel="select(.owner.login == \"$o\") | \"\(.id) \(.full_name) \(.private) \(.archived)\""
  # an App token lists its installation's repositories, which must be all; the gh login lists them through the owner
  if have=$(api "installation/repositories?per_page=1" --jq .repository_selection 2>&1); then
    [ "$have" = all ] || { err "$o: the App is installed on selected repositories only, so a new one goes unseen; install it on all"; return 0; }
    list=$(api --paginate "installation/repositories?per_page=100" --jq ".repositories[] | $sel" 2>/dev/null) || list=unreadable
  elif [[ $have != *"installation access token"* ]]; then list=unreadable
  elif jq -e --arg o "$o" '.orgs | has($o)' <<<"$STATE" >/dev/null; then
    list=$(api --paginate "orgs/$o/repos?type=all&per_page=100" --jq ".[] | $sel" 2>/dev/null) || list=unreadable
  else
    list=$(api --paginate "user/repos?affiliation=owner&per_page=100" --jq ".[] | $sel" 2>/dev/null) || list=unreadable
  fi
  { [ "$list" = unreadable ] || [ -z "$list" ]; } && { err "$o: repository list: cannot read it"; return 0; }
  while read -r id r private archived <&3; do
    seen+="$r "
    if [ "$archived" = true ]; then
      jq -e --arg r "$r" '.fork_policy_only // {} | has($r)' <<<"$STATE" >/dev/null && note "$r: archived, skipped"
      continue
    fi
    if [ "$private" = true ]; then
      jq -e --arg r "$r" '.repos | has($r)' <<<"$STATE" >/dev/null && privates+=("$id $r managed") || privates+=("$id $r")
      continue
    fi
    jq -e --arg r "$r" '.repos | has($r)' <<<"$STATE" >/dev/null && continue
    want=$(jq -c --arg r "$r" 'if .fork_policy_only // {} | has($r) then .defaults * .fork_policy_only[$r] else null end' <<<"$STATE")
    if [ "$want" != null ]; then say "-- $r (fork pull request policy only)"; fork_policy "$r" false "$want"; continue; fi
    missing+=("$r")
    have=$(read_json "repos/$r/actions/permissions/fork-pr-contributor-approval" '.approval_policy')
    if [ "$have" = '"unreadable"' ]; then err "$r: fork pull request policy: cannot read it"
    elif ! fork_floor false "$have"; then err "$r: outside contributors' fork pull requests run unapproved ($have); add it to settings/github.yml"; fi
  done 3<<<"$list"
  # after the public ones, so a position tells nothing about where a name sorts among them
  while read -r id r managed <&3; do
    [ -n "$r" ] || continue
    n=$((n + 1)); say "-- $(private_name "$r" "$n" "${#privates[@]}")"
    [ -z "$managed" ] || { OWNER_STEPS=$((OWNER_STEPS + 1)); say "  owner  $(private_name "$r" "$n" "${#privates[@]}"): a managed repository is now private: remove it from settings/github.yml"; }
    fork_policy "$r" true "$(jq -c .defaults <<<"$STATE")" "$(private_name "$r" "$n" "${#privates[@]}")"
  done 3< <(printf '%s\n' ${privates[@]+"${privates[@]}"} | sort -n) # bash 3.2 (macOS) calls an empty array unbound under set -u
  for r in $(jq -r --arg o "$o" '.fork_policy_only // {} | keys[] | select(startswith($o + "/"))' <<<"$STATE"); do
    case $seen in *" $r "*) ;; *) err "$r: in fork_policy_only, but not among the repositories of $o the token lists" ;; esac
  done
  if [ "${#missing[@]}" -eq 0 ]; then say "  ok     every public repository is in settings"
  else OWNER_STEPS=$((OWNER_STEPS + 1)); say "  owner  public repositories not in settings: ${missing[*]}; add one to repos once its checklist is done, a fork to fork_policy_only"; fi
}

self_test() {
  local w got
  # every repository's owner is an organization of the file or the user eikelandin, and each resolves
  jq -e '(.orgs | keys) as $o | .repos | keys | all(split("/")[0] | IN($o[] , "eikelandin"))' <<<"$STATE" >/dev/null
  # an entry's allowlist adds to the defaults, environments come from the entry
  w=$(repo_want RangeFoundry/brand)
  jq -e '.required_checks == ["check"] and (.allowlist | index("crate-ci/typos@*") and index("pnpm/action-setup@*"))
    and .repo.allow_merge_commit == false and .environments.npm == ["main"]' <<<"$w" >/dev/null
  jq -e '.required_checks == ["check"]' <<<"$(repo_want CedarLoom/brand)" >/dev/null
  # a default ruleset the entry sets to null is left out
  jq -e '.rulesets == {}' <<<"$(repo_want CedarLoom/extension-example)" >/dev/null
  # every fork pull request from an outside contributor waits for approval: each organization and repository wants it
  jq -e '[.org_defaults * (.orgs[]), .defaults * (.repos[], (.fork_policy_only // {})[]) | .fork_approval] | all(. == "all_external_contributors")' <<<"$STATE" >/dev/null
  # and each private repository runs no fork pull request workflow unapproved; fork_policy_only holds no managed repository
  while IFS= read -r got; do fork_floor true "$got"; done < <(jq -c '.org_defaults * (.orgs[]), .defaults | .private_fork_prs' <<<"$STATE")
  jq -e '(.orgs | keys) as $o | (.repos | keys) as $m | (.fork_policy_only // {} | keys | all(split("/")[0] | IN($o[], "eikelandin"))) and ([.fork_policy_only // {} | keys[] | IN($m[])] | any | not)' <<<"$STATE" >/dev/null
  # a private repository's name shows only in a local run that asks for it, never in GitHub Actions
  [ "$(private_name o/r 2 9)" = "private repository 2 of 9" ]
  [ "$(SETTINGS_SHOW_PRIVATE=1 GITHUB_ACTIONS='' private_name o/r 2 9)" = o/r ]
  [ "$(SETTINGS_SHOW_PRIVATE=1 GITHUB_ACTIONS=true private_name o/r 2 9)" = "private repository 2 of 9" ]
  # the floor: a public repository approves every outside contributor; a private one runs none or approves each, unprivileged
  fork_floor false '"all_external_contributors"'
  if fork_floor false '"first_time_contributors"' || fork_floor false '"first_time_contributors_new_to_github"' ||
    fork_floor true '{"run_workflows_from_fork_pull_requests":true,"require_approval_for_fork_pr_workflows":false,"send_write_tokens_to_workflows":false,"send_secrets_and_variables":false}' ||
    fork_floor true '{"run_workflows_from_fork_pull_requests":true,"require_approval_for_fork_pr_workflows":true,"send_write_tokens_to_workflows":false,"send_secrets_and_variables":true}' ||
    fork_floor true '{"run_workflows_from_fork_pull_requests":true,"require_approval_for_fork_pr_workflows":true,"send_write_tokens_to_workflows":true,"send_secrets_and_variables":false}'; then return 1; fi
  fork_floor true '{"run_workflows_from_fork_pull_requests":true,"require_approval_for_fork_pr_workflows":true,"send_write_tokens_to_workflows":false,"send_secrets_and_variables":false}'
  # the release refs of CedarLoom/cedarloom: four rulesets beside the defaults; the release App is the only bypass actor, of the
  # three rulesets that let it create a plugin tag or a release tag and update stable; the rules that forbid force pushes, deletion and a moved tag have none
  w=$(repo_want CedarLoom/cedarloom)
  jq -e '(.rulesets | keys) == ["main","release refs: only the release App creates plugin tags","release refs: only the release App creates release tags","release refs: only the release App updates stable","stable: no force push or delete","tags: no move or delete"]
    and ([.rulesets[] | select((.bypass_actors // []) | length > 0)] | length) == 3
    and all(.rulesets[].bypass_actors // []; all(.actor_id == 5814910 and .actor_type == "Integration"))
    and (.rulesets["stable: no force push or delete"] | (.bypass_actors // []) == [] and (.rules | map(.type) == ["non_fast_forward","deletion"]))
    and (.rulesets["release refs: only the release App creates plugin tags"].rules | map(.type) == ["creation"])
    and (.rulesets["release refs: only the release App updates stable"].rules | map(.type) == ["update"])' <<<"$w" >/dev/null
  # release tags v*: the release App alone creates them in six repositories, administrators too in CedarLoom/.github
  jq -e '[.repos | to_entries[] | .key as $r | .value.rulesets // {} | .[] | select(.include == ["refs/tags/v*"])
      | {r: $r, ok: (.target == "tag" and .rules == [{type: "creation"}]), by: [.bypass_actors[] | "\(.actor_type) \(.actor_id) \(.bypass_mode)"]}]
    | all(.ok) and (map(select(.by == ["Integration 5814910 always"]) | .r) | sort) == (["cedarloom","directory","orca-cedarloom","orca-cswap","orca-ponytail"] | map("CedarLoom/" + .)) + ["LandinHaus/workflows"]
    and map(select(.by != ["Integration 5814910 always"]) | {r, by}) == [{r: "CedarLoom/.github", by: ["Integration 5814910 always","RepositoryRole 5 always"]}]' <<<"$STATE" >/dev/null
  if repo_want nobody/nothing >/dev/null 2>&1; then return 1; fi
  # the organization allowlist is the union of its repositories' allowlists, and only its own
  got=$(org_allowlist RangeFoundry)
  jq -e 'index("pnpm/action-setup@*") and index("crate-ci/typos@*") and (index("CedarLoom/.github/.github/workflows/*@*") | not)' <<<"$got" >/dev/null
  # rules: live parameters stay under wanted ones, other rule types stay, required checks fill in
  got=$(desired_rules "$(jq -c '.rulesets.main' <<<"$w")" '["check","e2e"]' <<<'{"rules":[{"type":"update"},{"type":"pull_request","parameters":{"allowed_merge_methods":["merge","squash"],"required_review_thread_resolution":false,"automatic_copilot_code_review_enabled":false}},{"type":"required_status_checks","parameters":{"required_status_checks":[{"context":"checks","integration_id":15368}]}}]}')
  jq -e '[.[].type] | sort == ["code_scanning","deletion","merge_queue","non_fast_forward","pull_request","required_linear_history","required_signatures","required_status_checks","update"]' <<<"$got" >/dev/null
  jq -e '.[] | select(.type == "pull_request") | .parameters | .allowed_merge_methods == ["squash"] and .required_review_thread_resolution and .automatic_copilot_code_review_enabled == false' <<<"$got" >/dev/null
  jq -e '.[] | select(.type == "required_status_checks") | .parameters.required_status_checks == [{"context":"check","integration_id":15368},{"context":"e2e","integration_id":15368}]' <<<"$got" >/dev/null
  jq -e '.[] | select(.type == "deletion") | has("parameters") | not' <<<"$got" >/dev/null
  # a compliant ruleset matches whatever the order; a changed or missing rule does not
  rules_match "$got" "$(jq -c 'reverse' <<<"$got")"
  if rules_match "$got" "$(jq -c 'map(if .type == "pull_request" then .parameters.allowed_merge_methods = ["merge","squash"] else . end)' <<<"$got")" ||
    rules_match "$got" "$(jq -c 'map(select(.type != "code_scanning"))' <<<"$got")" ||
    rules_match "$got" "$(jq -c '. + [{"type":"creation"}]' <<<"$got")"; then return 1; fi
  # the merge queue of main: a changed parameter or a missing rule is a difference; a personal account has no queue
  got=$(jq -c '.rulesets.main.rules' <<<"$w")
  jq -e '.[] | select(.type == "merge_queue") | .parameters | .merge_method == "SQUASH" and .max_entries_to_merge == 5' <<<"$got" >/dev/null
  if rules_match "$got" "$(jq -c 'map(if .type == "merge_queue" then .parameters.max_entries_to_merge = 6 else . end)' <<<"$got")" ||
    rules_match "$got" "$(jq -c 'map(select(.type != "merge_queue"))' <<<"$got")"; then return 1; fi
  jq -e '.rulesets.main.rules | length > 0 and all(.type != "merge_queue")' <<<"$(repo_want eikelandin/.github)" >/dev/null
  # the tag ruleset of a repository without one: update and deletion only
  got=$(desired_rules "$(jq -c '.rulesets["tags: no move or delete"]' <<<"$w")" '["check"]' <<<'{}')
  [ "$got" = '[{"type":"update"},{"type":"deletion"}]' ]
  # scope: refs/heads/<default branch> is ~DEFAULT_BRANCH; a bypass actor, another ref or evaluate mode is a change
  got=$(jq -c '.rulesets.main | {enforcement: "active", target, bypass_actors: [], conditions: {ref_name: {include, exclude: []}}}' <<<"$w" | scope_of main)
  [ "$(scope_of main <<<'{"enforcement":"active","target":"branch","bypass_actors":[],"conditions":{"ref_name":{"include":["refs/heads/main"],"exclude":[]}}}')" = "$got" ]
  [ "$(scope_of main <<<'{"enforcement":"active","target":"branch","bypass_actors":[{"actor_id":5,"actor_type":"RepositoryRole","bypass_mode":"always"}],"conditions":{"ref_name":{"include":["~DEFAULT_BRANCH"],"exclude":[]}}}')" != "$got" ]
  [ "$(scope_of main <<<'{"enforcement":"evaluate","target":"branch","bypass_actors":[],"conditions":{"ref_name":{"include":["~DEFAULT_BRANCH"],"exclude":[]}}}')" != "$got" ]
  [ "$(scope_of dev <<<'{"enforcement":"active","target":"branch","bypass_actors":[],"conditions":{"ref_name":{"include":["refs/heads/main"],"exclude":[]}}}')" != "$got" ]
  [ "$(scope_of main <<<'{"enforcement":"active","target":"branch","bypass_actors":[],"conditions":{"ref_name":{"include":["~DEFAULT_BRANCH"],"exclude":["refs/heads/main"]}}}')" != "$got" ]
  # settle: an equal value is ok, a different one a change, an unreadable one an error; plan never applies
  MODE=plan CHANGES=0 ERRORS=0
  settle t same '"a"' '"a"' : -- false >/dev/null; [ "$CHANGES" = 0 ]
  settle t differs '"a"' '"b"' : -- false >/dev/null; [ "$CHANGES" = 1 ]; [ "$ERRORS" = 0 ]
  settle t unreadable '"unreadable"' '"b"' : -- false >/dev/null; [ "$CHANGES" = 1 ]; [ "$ERRORS" = 1 ]
  # the allowlist, on a stubbed API: the same entries in another order are ok, a missing or extra entry is a change
  api() {
    case $1 in */selected-actions) echo '{"github_owned_allowed":true,"verified_allowed":false,"patterns_allowed":["b@*","a@*"]}' ;;
      *) echo '{"enabled":true,"allowed_actions":"selected","sha_pinning_required":true}' ;; esac | jq -r "$3"
  }
  local p='{"enabled":true,"allowed_actions":"selected","sha_pinning_required":true}'
  CHANGES=0; actions_policy t repos/o/r "$p" '["a@*","b@*"]' >/dev/null; [ "$CHANGES" = 0 ]
  actions_policy t repos/o/r "$p" '["b@*","a@*"]' >/dev/null; [ "$CHANGES" = 0 ]
  actions_policy t repos/o/r "$p" '["a@*"]' >/dev/null; [ "$CHANGES" = 1 ]
  actions_policy t repos/o/r "$p" '["a@*","b@*","c@*"]' >/dev/null; [ "$CHANGES" = 2 ]
  actions_policy t repos/o/r '{"enabled":true,"allowed_actions":"all","sha_pinning_required":true}' '["a@*","b@*"]' >/dev/null; [ "$CHANGES" = 3 ]; [ "$ERRORS" = 1 ]
  # every repository setting of the file has a GraphQL field to read it by
  jq -e --argjson f "$REPO_FIELDS" '[.defaults.repo, (.repos[] | .repo // {})] | map(keys[]) | all(. as $k | $f | has($k))' <<<"$STATE" >/dev/null
  # an organization's repository: covered by the organization's list, or an error naming what it lacks
  ERRORS=0; allowlist_covered o/r '["a@*"]' >/dev/null; [ "$ERRORS" = 0 ]
  [ "$(allowlist_covered o/r '["a@*","c@*"]')" = "  ERROR  o/r: the organization allowlist lacks c@*" ]
  # shellcheck disable=SC2329 # called by allowlist_covered
  api() { echo '{"github_owned_allowed":false,"verified_allowed":true,"patterns_allowed":["a@*"]}' | jq -r "$3"; }
  [ "$(allowlist_covered o/r '["a@*"]')" = "  ERROR  o/r: the organization allowlist lacks GitHub-owned actions (verified creators are allowed)" ]
  # the organization gate: selected passes; otherwise a plan of the organization waits, anything else is an error
  local rc
  api() { echo '{"allowed_actions":"selected"}' | jq -r "$3"; }
  ERRORS=0; org_gate o/r; [ "$ERRORS" = 0 ]
  api() { echo '{"allowed_actions":"all"}' | jq -r "$3"; }
  SCOPE="" MODE=plan; rc=0; org_gate o/r || rc=$?; [ "$rc" = 1 ]; [ "$ERRORS" = 0 ]
  SCOPE="o/r"; rc=0; org_gate o/r >/dev/null || rc=$?; [ "$rc" = 2 ]; [ "$ERRORS" = 1 ]
  SCOPE="" MODE=apply; rc=0; org_gate o/r >/dev/null || rc=$?; [ "$rc" = 2 ]; [ "$ERRORS" = 2 ]
  api() { return 1; }
  MODE=plan; rc=0; org_gate o/r >/dev/null || rc=$?; [ "$rc" = 2 ]; [ "$ERRORS" = 3 ]
  # a ruleset read without bypass_actors (a token without write access): their number is compared; apply writes nothing
  local wrote rlist='[{"id":1,"name":"t","source_type":"Repository"}]'; wrote=$(mktemp); local rs='{"target":"branch","include":["refs/heads/stable"],"bypass_actors":[{"actor_id":5,"actor_type":"Integration","bypass_mode":"always"}],"rules":[{"type":"update"}]}'
  local actors=1 live='{"id":1,"enforcement":"active","target":"branch","conditions":{"ref_name":{"include":["refs/heads/stable"],"exclude":[]}},"rules":[{"type":"update"}]}'
  # shellcheck disable=SC2329 # called by ruleset
  api() {
    case $1 in
      graphql) echo "{\"data\":{\"repository\":{\"ruleset\":{\"bypassActors\":{\"totalCount\":$actors}}}}}" ;;
      repos/o/r) echo '{"default_branch":"main"}' ;;
      repos/o/r/rulesets/1) echo "$live" ;;
      repos/o/r/rulesets*) echo "$rlist" ;;
    esac | if [ "${2:-}" = --jq ]; then jq -r "$3"; else cat; fi
  }
  # shellcheck disable=SC2329 # called by ruleset
  api_body() { printf '%s' "$3" > "$wrote"; echo '{"id":1}'; }
  MODE=plan CHANGES=0 ERRORS=0
  [ "$(ruleset o/r t "$rs" '[]')" = "$(printf '%s\n' "  note   ruleset 't': bypass actors compared by number only, this token cannot read who they are" "  ok     ruleset 't'")" ]
  ruleset o/r t "$rs" '[]' >/dev/null; [ "$CHANGES" = 0 ]
  # an actor added by hand is a change, also where the file names none; a number it cannot read is an error
  local none; none=$(jq -c 'del(.bypass_actors)' <<<"$rs")
  actors=2; ruleset o/r t "$rs" '[]' >/dev/null; [ "$CHANGES" = 1 ]
  actors=1; ruleset o/r t "$none" '[]' >/dev/null; [ "$CHANGES" = 2 ]
  actors=0; [ "$(ruleset o/r t "$none" '[]')" = "  ok     ruleset 't'" ]
  actors=null; ruleset o/r t "$none" '[]' >/dev/null; [ "$CHANGES" = 2 ]; [ "$ERRORS" = 1 ]
  actors=1 CHANGES=0 ERRORS=0
  live=$(jq -c '.rules = [{"type":"deletion"}]' <<<"$live")
  MODE=apply; ruleset o/r t "$rs" '[]' >/dev/null; [ "$CHANGES" = 1 ]; [ "$ERRORS" = 1 ]; [ ! -s "$wrote" ]
  # readable and the same: ok; readable without the file's bypass actor: a change, and apply writes the file's actors
  live=$(jq -c '.rules = [{"type":"update"}] | .bypass_actors = [{"actor_id":5,"actor_type":"Integration","bypass_mode":"always"}]' <<<"$live")
  MODE=plan CHANGES=0; ruleset o/r t "$rs" '[]' >/dev/null; [ "$CHANGES" = 0 ]
  live=$(jq -c '.bypass_actors = []' <<<"$live")
  ruleset o/r t "$rs" '[]' >/dev/null; [ "$CHANGES" = 1 ]
  MODE=apply; ruleset o/r t "$rs" '[]' >/dev/null
  jq -e '.bypass_actors == [{"actor_id":5,"actor_type":"Integration","bypass_mode":"always"}]' "$wrote" >/dev/null
  # a ruleset not yet there is new, not hidden: plan shows a change without a note, apply creates it with the file's actors
  rlist='[]'; : > "$wrote"
  MODE=plan CHANGES=0 NOTES=0; ruleset o/r t "$rs" '[]' >/dev/null; [ "$CHANGES" = 1 ]; [ "$NOTES" = 0 ]
  MODE=apply; ruleset o/r t "$rs" '[]' >/dev/null
  jq -e '.bypass_actors == [{"actor_id":5,"actor_type":"Integration","bypass_mode":"always"}]' "$wrote" >/dev/null
  rm -f "$wrote"
  # bash 3.2 (macOS) calls an empty array unbound under set -u: no bare quoted array expansion; CI's bash 5 cannot show it
  if grep -nE '(^|[^+])"\$\{[A-Za-z_]+\[@\]\}"' "${BASH_SOURCE[0]}"; then return 1; fi
  # quiet keeps stderr only where private names show anyway
  [ -z "$(quiet sh -c 'echo e >&2' 2>&1)" ]
  [ "$(SETTINGS_SHOW_PRIVATE=1 GITHUB_ACTIONS='' quiet sh -c 'echo e >&2' 2>&1)" = e ]
  # sweep of a user account, on a stubbed API: private repositories by id, a managed one made private among them, unnamed;
  # an archived fork of fork_policy_only is a note, not an error
  local out listed='[{"id":30,"full_name":"eikelandin/zeta","private":true,"archived":false,"owner":{"login":"eikelandin"}},
    {"id":10,"full_name":"eikelandin/alpha","private":true,"archived":false,"owner":{"login":"eikelandin"}},
    {"id":5,"full_name":"eikelandin/claude-swap","private":false,"archived":true,"owner":{"login":"eikelandin"}},
    {"id":6,"full_name":"eikelandin/paperless-gpt","private":false,"archived":false,"owner":{"login":"eikelandin"}},
    {"id":7,"full_name":"eikelandin/eikelandin","private":true,"archived":false,"owner":{"login":"eikelandin"}}]'
  # shellcheck disable=SC2329 # called by sweep and check_repo
  api() {
    local path="" filter="" body
    while [ $# -gt 0 ]; do case $1 in --jq) filter=$2; shift 2 ;; -*) shift ;; *) path=$1; shift ;; esac; done
    case $path in
      installation/*) echo 'You must authenticate with an installation access token'; return 1 ;;
      user/repos*) body=$listed ;;
      */fork-pr-contributor-approval) body='{"approval_policy":"all_external_contributors"}' ;;
      */fork-pr-workflows-private-repos) body='{"run_workflows_from_fork_pull_requests":false,"send_write_tokens_to_workflows":false,"send_secrets_and_variables":false,"require_approval_for_fork_pr_workflows":false}' ;;
      repos/*) body='{"private":true}' ;;
    esac
    if [ -n "$filter" ]; then jq -r "$filter" <<<"$body"; else echo "$body"; fi
  }
  out=$(mktemp)
  MODE=plan CHANGES=0 ERRORS=0 NOTES=0 OWNER_STEPS=0; sweep eikelandin > "$out"
  [ "$ERRORS" = 0 ]; [ "$CHANGES" = 0 ]; [ "$NOTES" = 1 ]; grep -qx '  note   eikelandin/claude-swap: archived, skipped' "$out"
  # the managed repository made private (id 7, so number 1) is an owner step by its number only
  [ "$OWNER_STEPS" = 1 ]; grep -qx "  owner  private repository 1 of 3: a managed repository is now private: remove it from settings/github.yml" "$out"
  [ "$(grep -c '^-- private repository [1-3] of 3$' "$out")" = 3 ]; if grep -qE 'zeta|alpha|eikelandin/eikelandin' "$out"; then return 1; fi
  SETTINGS_SHOW_PRIVATE=1 GITHUB_ACTIONS='' sweep eikelandin > "$out"
  [ "$(grep -E '^-- eikelandin/(eikelandin|alpha|zeta)$' "$out" | tr '\n' ' ')" = "-- eikelandin/eikelandin -- eikelandin/alpha -- eikelandin/zeta " ]
  # no private repository at all, under set -u
  listed=$(jq -c 'map(select(.private == false))' <<<"$listed"); sweep eikelandin > "$out"; [ "$ERRORS" = 0 ]
  # a managed repository made private is an owner step, not an error
  # check_repo leaves it to sweep in a run of its owner, and in a run of the repository alone reports it without its name
  OWNER_STEPS=0 SCOPE=""; check_repo eikelandin/eikelandin > "$out"; [ "$OWNER_STEPS" = 0 ]; [ ! -s "$out" ]
  SCOPE=eikelandin/eikelandin; check_repo eikelandin/eikelandin > "$out"; [ "$OWNER_STEPS" = 1 ]; [ "$ERRORS" = 0 ]
  grep -qx "  owner  a managed repository is now private: remove it from settings/github.yml" "$out"; if grep -q 'eikelandin/eikelandin' "$out"; then return 1; fi
  SETTINGS_SHOW_PRIVATE=1 GITHUB_ACTIONS='' check_repo eikelandin/eikelandin > "$out"; grep -qx "  owner  eikelandin/eikelandin: a managed repository is now private: remove it from settings/github.yml" "$out"
  SCOPE=""
  # an archived managed repository is one owner step: no setting of it is read or compared; an archived private one stays unnamed
  # shellcheck disable=SC2329 # called by check_repo
  api() { [ "$1" = repos/o/r ] || return 1; jq -r "$3" <<<'{"private":false,"archived":true}'; }
  OWNER_STEPS=0; check_repo o/r > "$out"; [ "$OWNER_STEPS" = 1 ]; [ "$ERRORS" = 0 ]; [ "$CHANGES" = 0 ]
  [ "$(cat "$out")" = "$(printf '%s\n' '-- o/r' '  owner  o/r: archived, skipped: remove it from settings/github.yml')" ]
  # shellcheck disable=SC2329 # called by check_repo
  api() { jq -r "$3" <<<'{"private":true,"archived":true}'; }
  SCOPE=o/r; check_repo o/r > "$out"; if grep -q 'o/r' "$out"; then return 1; fi
  SCOPE=""
  rm -f "$out"
  say "self-test ok"
}

case ${1:-} in
  --self-test) self_test; exit ;;
  plan | apply) MODE=$1; shift ;;
  *) echo "usage: settings.sh plan|apply [owner/repo|owner ...] | --self-test" >&2; exit 2 ;;
esac
# Optional arguments narrow the run: an owner covers its organization settings and repositories, owner/repo one repository.
SCOPE="$*"
for a in $SCOPE; do
  jq -e --arg a "$a" '(.repos | has($a)) or ([(.orgs | keys[]), (.repos | keys[] | split("/")[0])] | index($a))' <<<"$STATE" >/dev/null ||
    { echo "settings.sh: $a is neither an owner nor a repository under repos (a fork or private repository: give its owner)" >&2; exit 2; }
done

for OWNER in $(jq -r '[(.orgs | keys[]), (.repos | keys[] | split("/")[0])] | unique[]' <<<"$STATE"); do
  repos=$(jq -r --arg o "$OWNER" '.repos | keys[] | select(startswith($o + "/"))' <<<"$STATE")
  in_scope "$OWNER" || [ -n "$(for r in $repos; do in_scope "$r" && echo "$r"; done)" ] || continue
  say ""; say "=== $OWNER"
  if in_scope "$OWNER"; then
    jq -e --arg o "$OWNER" '.orgs | has($o)' <<<"$STATE" >/dev/null && check_org "$OWNER"
    sweep "$OWNER"
  fi
  for r in $repos; do in_scope "$r" && check_repo "$r"; done
done
say ""
[ "$NOTES" -eq 0 ] || say "notes: $NOTES, listed in the run log"
say "changes: $CHANGES, owner steps: $OWNER_STEPS, errors: $ERRORS"
[ "$ERRORS" -eq 0 ]
