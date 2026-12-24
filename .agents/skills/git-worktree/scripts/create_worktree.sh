#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: create_worktree.sh <branch> [destination] [start-point]

Creates a Git worktree under ../activity-monitor.worktrees relative to the main
checkout by default, checks out (or creates) <branch>, and runs flutter pub get.

An existing local branch is opened as it is. Otherwise the branch is created from
[start-point], or from the remote branch of the same name as last fetched, which
it then tracks, or from HEAD.
EOF
}

if (( $# < 1 || $# > 3 )); then
  usage >&2
  exit 64
fi

branch=$1
common_git_dir=$(git rev-parse --path-format=absolute --git-common-dir)
main_checkout=$(dirname "$common_git_dir")
destination=${2:-"$(dirname "$main_checkout")/activity-monitor.worktrees/${branch//\//-}"}
start_point=${3:-}

git check-ref-format --branch "$branch" >/dev/null
# Git accepts "@" here, but reads it as HEAD everywhere else.
if [[ "$branch" == @ ]]; then
  printf "fatal: '%s' is not a valid branch name\n" "$branch" >&2
  exit 65
fi

if [[ -e "$destination" ]]; then
  printf 'Destination already exists: %s\n' "$destination" >&2
  exit 73
fi

local_branch=false
remote_branches=()
if git show-ref --verify --quiet "refs/heads/$branch"; then
  local_branch=true
elif [[ -z "$start_point" ]]; then
  while read -r remote; do
    if git show-ref --verify --quiet "refs/remotes/$remote/$branch"; then
      remote_branches+=("$remote/$branch")
    fi
  done < <(git remote)
fi

if (( ${#remote_branches[@]} > 1 )); then
  printf 'The branch exists on several remotes. Pass one as the start point: %s\n' \
    "${remote_branches[*]}" >&2
  exit 65
fi

mkdir -p "$(dirname "$destination")"

if [[ "$local_branch" == true ]]; then
  git worktree add "$destination" "$branch"
elif (( ${#remote_branches[@]} == 1 )); then
  git worktree add --track -b "$branch" "$destination" \
    "refs/remotes/${remote_branches[0]}"
else
  git worktree add -b "$branch" "$destination" "${start_point:-HEAD}"
fi

destination=$(CDPATH= cd -- "$destination" && pwd)

if ! (cd "$destination/app" && flutter pub get); then
  {
    printf 'The worktree was created, but its dependencies are not ready.\n'
    printf 'To finish it: cd %q && flutter pub get\n' "$destination/app"
    printf 'To remove it: git -C %q worktree remove %q\n' \
      "$main_checkout" "$destination"
  } >&2
  exit 69
fi

printf 'Worktree ready: %s\n' "$destination"
