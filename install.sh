#!/bin/bash
# Install the claude-skills workflows into the user-level Claude Code config
# (~/.claude) by symlinking. Idempotent; run again after git pull (symlinks
# track the repo automatically).
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILLS_DIR="$HOME/.claude/skills"

mkdir -p "$SKILLS_DIR"

for skill in "$REPO_DIR"/skills/*/; do
  name="$(basename "$skill")"
  target="$SKILLS_DIR/$name"
  if [ -e "$target" ] && [ ! -L "$target" ]; then
    echo "SKIP $name: $target exists and is not a symlink (resolve manually)"
    continue
  fi
  ln -sfn "$skill" "$target"
  echo "linked skill: $name"
done

chmod +x "$REPO_DIR"/skills/*/scripts/*.sh

echo "done. Skills available in every project as /direct-workflow and /dual-review."
