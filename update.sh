#!/usr/bin/env bash

BASE_BRANCH="master"
FEATURE_BRANCH="merged"

git checkout "$FEATURE_BRANCH"

# start rebase (don't stop script if it fails)
git rebase "$BASE_BRANCH" || true

while git rev-parse --git-path rebase-merge >/dev/null 2>&1 || \
      git rev-parse --git-path rebase-apply >/dev/null 2>&1; do

  echo "---- resolving conflicts ----"

  git ls-files -u | cut -f2 | sort -u | while read -r file; do
    echo "conflict: $file"

    if git cat-file -e "HEAD:$file" 2>/dev/null; then
      # keep master version
      git checkout --ours -- "$file" 2>/dev/null || true
      git add "$file"
      echo "  -> kept master"
    else
      # file deleted in master
      git rm -f "$file" 2>/dev/null || true
      echo "  -> removed (deleted in master)"
    fi
  done

  # continue without opening editor
  GIT_EDITOR=true git rebase --continue || true

done

echo "✅ rebase finished"
