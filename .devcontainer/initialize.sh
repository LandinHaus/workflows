#!/bin/sh
# initializeCommand: runs on the host before the container starts and writes .devcontainer/.env for compose.yaml.
set -eu
# Physical paths, so the mounts match the workspaceFolder the devcontainer CLI resolves.
workspace=$(pwd -P)
gitcommon=$(git rev-parse --git-common-dir)
common=$(cd "$gitcommon" && pwd -P)
# One compose project per checkout; COMPOSE_PROJECT_NAME in the environment still wins.
project=workflows-$(printf %s "$workspace" | cksum | cut -d ' ' -f 1)
env=.devcontainer/.env
# The container can write .env. Remove it rather than write through a link it planted; noclobber refuses a new link to
# a file or a dangling one.
rm -f "$env"
set -C
printf 'PROJECT=%s\nWORKSPACE=%s\nGIT_COMMON=%s\n' "$project" "$workspace" "$common" > "$env"
