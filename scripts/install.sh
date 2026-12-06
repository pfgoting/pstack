#!/usr/bin/env bash
# Install this fork's pstack on this machine: every skill not yet under
# ~/.agents/skills, and a symlink in Claude Code's agents folder for each file
# in agents/. The skills CLI installs skills only, so agents need the second step.
# Run from anywhere. Running it again skips what is already installed.
set -euo pipefail

FORK_SLUG=pfgoting/pstack
INSTALLED="$HOME/.agents/skills"
AGENTS_DIR="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/agents"

cd "$(git -C "$(dirname "$0")" rev-parse --show-toplevel)"
root=$(pwd)

echo "1/2 Install missing skills from $FORK_SLUG"
missing=()
for dir in skills/*/; do
  name=$(basename "$dir")
  [ -e "$INSTALLED/$name" ] || missing+=("$name")
done
if [ ${#missing[@]} -eq 0 ]; then
  echo "All skills already installed."
else
  echo "Installing: ${missing[*]}"
  npx --yes skills add "$FORK_SLUG" -g -y -s "${missing[@]}" || true
  for name in "${missing[@]}"; do
    [ -e "$INSTALLED/$name" ] || echo "Install of $name failed." >&2
  done
fi

echo "2/2 Link agents into $AGENTS_DIR"
mkdir -p "$AGENTS_DIR"
for src in "$root"/agents/*.md; do
  name=$(basename "$src")
  dst="$AGENTS_DIR/$name"
  if [ "$(readlink "$dst" 2>/dev/null)" = "$src" ]; then
    echo "Already linked: $name"
  elif [ -e "$dst" ] || [ -L "$dst" ]; then
    echo "Skipped $name: $dst exists and is not a link to this repo." >&2
  else
    # A link, not a copy, so a pull or sync updates the agent too.
    ln -s "$src" "$dst"
    echo "Linked: $name"
  fi
done

echo "Done."
