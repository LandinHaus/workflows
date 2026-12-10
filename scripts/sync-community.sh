#!/bin/sh
# Writes templates/community/ into a clone of <owner>/.github: .github/pull_request_template.md and
# .github/ISSUE_TEMPLATE/, which it replaces whole. The owner comes from the clone's origin and fills <owner>.
# Usage: scripts/sync-community.sh <path to a clone of owner/.github>
set -eu
src=$(cd "$(dirname "$0")/../templates/community" && pwd)
dest=${1:?usage: scripts/sync-community.sh <path to a clone of owner/.github>}
owner=$(git -C "$dest" remote get-url origin | sed -E 's#^.*github\.com[:/]([^/]+)/\.github(\.git)?$#\1#')
case $owner in
  '' | */* | *:*) echo "sync-community: the origin of $dest is not a GitHub <owner>/.github repository" >&2; exit 1 ;;
esac
rm -rf "$dest/.github/ISSUE_TEMPLATE"
mkdir -p "$dest/.github/ISSUE_TEMPLATE"
cp "$src/pull_request_template.md" "$dest/.github/pull_request_template.md"
for f in "$src"/ISSUE_TEMPLATE/*; do
  sed "s#<owner>#$owner#g" "$f" > "$dest/.github/ISSUE_TEMPLATE/${f##*/}"
done
echo "sync-community: wrote the templates for $owner into $dest/.github"
