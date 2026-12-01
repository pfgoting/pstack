#!/usr/bin/env bash
# Rebase the current branch onto backnotprop/pstack, push it to the pfgoting
# fork, then refresh the pstack skills installed under ~/.agents/skills.
# Run from anywhere. If the rebase conflicts, resolve it, run
# `git rebase --continue`, and run this script again.
set -euo pipefail

UPSTREAM=upstream
FORK=pfgoting
FORK_SLUG=pfgoting/pstack
LOCK="$HOME/.agents/.skill-lock.json"
INSTALLED="$HOME/.agents/skills"

cd "$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"

git_dir=$(git rev-parse --git-dir)
if [ -d "$git_dir/rebase-merge" ] || [ -d "$git_dir/rebase-apply" ]; then
  echo "A rebase is in progress. Resolve it, run 'git rebase --continue', then run this again." >&2
  exit 1
fi

if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
  echo "Working tree has uncommitted changes. Commit or stash them first." >&2
  exit 1
fi

echo "1/3 Rebase onto $UPSTREAM/main"
git fetch "$UPSTREAM"
git fetch "$FORK"
git rebase "$UPSTREAM/main" || {
  echo "Rebase stopped on conflicts. During a rebase 'ours' is upstream, so" >&2
  echo "'git checkout --ours -- <file>' keeps upstream's file. Reapply your edit, then:" >&2
  echo "  git add <file> && git rebase --continue && $0" >&2
  exit 1
}

echo "2/3 Push to $FORK/main"
if [ "$(git rev-parse HEAD)" = "$(git rev-parse "$FORK/main")" ]; then
  echo "Fork already matches HEAD."
else
  # The lease pins the fork tip we just fetched, so a push from elsewhere is not overwritten.
  git push --force-with-lease="main:$(git rev-parse "$FORK/main")" "$FORK" HEAD:main
fi

echo "3/3 Update installed skills from $FORK_SLUG"
backup="${TMPDIR:-/tmp}/pstack-skills-backup-$(date +%Y%m%d-%H%M%S).tgz"
tar czf "$backup" -C "$HOME" .agents/skills .agents/.skill-lock.json
echo "Backup: $backup"

# skills update only touches installed skills, and the lockfile names the ones from this fork.
installed=$(python3 - "$LOCK" "$FORK_SLUG" <<'EOF'
import json, sys
lock = json.load(open(sys.argv[1]))
print(' '.join(k for k, v in lock['skills'].items() if v.get('source') == sys.argv[2]))
EOF
)
# shellcheck disable=SC2086
npx --yes skills update -g -y $installed

# Skills added upstream since the last install are not in the lockfile, so add them by name.
for dir in skills/*/; do
  name=$(basename "$dir")
  if [ ! -e "$INSTALLED/$name" ]; then
    echo "Installing new skill: $name"
    npx --yes skills add "$FORK_SLUG" --skill "$name" -g -y || true
    [ -e "$INSTALLED/$name" ] || echo "Install of $name failed." >&2
  fi
done

echo "Done."
