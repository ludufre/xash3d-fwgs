#!/usr/bin/env bash
#
# sync-files-from-remote.sh
#
# For every file that was modified in commits between <start-commit> (exclusive)
# and HEAD on the current branch, replace that file's content with the version
# from a remote branch (default: origin/main) and stage the result, ready to
# commit. Nothing is committed automatically.
#
# Usage:
#   ./sync-files-from-remote.sh <start-commit-hash> [remote/branch]
#
# Examples:
#   ./sync-files-from-remote.sh abc1234
#   ./sync-files-from-remote.sh abc1234 upstream/main
#
set -euo pipefail

usage() {
  echo "Usage: $0 <start-commit-hash> [remote-branch]" >&2
  echo "  start-commit-hash : commit to start from (exclusive) on current branch" >&2
  echo "  remote-branch     : remote/branch to pull file versions from (default: origin/main)" >&2
  exit 1
}

[ $# -ge 1 ] || usage

START_COMMIT="$1"
REMOTE_BRANCH="${2:-origin/main}"

# --- Sanity checks -----------------------------------------------------

git rev-parse --is-inside-work-tree >/dev/null 2>&1 || {
  echo "Error: not inside a git repository." >&2
  exit 1
}

# Refuse to run if tracked files have uncommitted changes, so nothing gets
# clobbered. Untracked files are fine — they're irrelevant to this script.
if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
  echo "Error: tracked files have uncommitted changes. Commit or stash them first." >&2
  exit 1
fi

git rev-parse --verify "${START_COMMIT}^{commit}" >/dev/null 2>&1 || {
  echo "Error: '${START_COMMIT}' is not a valid commit." >&2
  exit 1
}

CURRENT_BRANCH=$(git rev-parse --abbrev-ref HEAD)

# Make sure we have an up-to-date copy of the remote branch.
REMOTE_NAME="${REMOTE_BRANCH%%/*}"
if git remote | grep -qx "$REMOTE_NAME"; then
  git fetch "$REMOTE_NAME"
fi

git rev-parse --verify "${REMOTE_BRANCH}^{commit}" >/dev/null 2>&1 || {
  echo "Error: '${REMOTE_BRANCH}' is not a valid ref (fetch it first if needed)." >&2
  exit 1
}

echo "Current branch : ${CURRENT_BRANCH}"
echo "Commit range   : ${START_COMMIT}..HEAD"
echo "Source branch  : ${REMOTE_BRANCH}"
echo

# --- Collect files touched between START_COMMIT and HEAD ---------------

FILES=()
while IFS= read -r line; do
  [ -n "$line" ] && FILES+=("$line")
done < <(git diff --name-only "${START_COMMIT}" HEAD -- | sort -u)

if [ ${#FILES[@]} -eq 0 ]; then
  echo "No files changed between ${START_COMMIT} and HEAD. Nothing to do."
  exit 0
fi

echo "Files changed in range (${#FILES[@]}):"
printf '  %s\n' "${FILES[@]}"
echo

# --- Replace each file with its version from the remote branch ---------

UPDATED=()
SKIPPED=()

for f in "${FILES[@]}"; do
  if git cat-file -e "${REMOTE_BRANCH}:${f}" 2>/dev/null; then
    git checkout "${REMOTE_BRANCH}" -- "$f"
    UPDATED+=("$f")
  else
    # File doesn't exist on the remote branch (e.g. it's new, or was deleted there).
    SKIPPED+=("$f")
  fi
done

# --- Summary -------------------------------------------------------------

echo "Updated & staged from ${REMOTE_BRANCH} (${#UPDATED[@]}):"
if [ ${#UPDATED[@]} -gt 0 ]; then
  printf '  %s\n' "${UPDATED[@]}"
else
  echo "  (none)"
fi

if [ ${#SKIPPED[@]} -gt 0 ]; then
  echo
  echo "Skipped — not found on ${REMOTE_BRANCH} (${#SKIPPED[@]}):"
  printf '  %s\n' "${SKIPPED[@]}"
fi

echo
echo "Done. Review with:"
echo "  git status"
echo "  git diff --staged"
echo "Then commit when you're happy with the result."
