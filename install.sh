#!/bin/bash
# Install the claude-skills workflows into the user-level Claude Code config
# (~/.claude) by symlinking. Idempotent; run again after git pull (symlinks
# track the repo automatically).
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SKILLS_DIR="$HOME/.claude/skills"
AGENTS_DIR="$HOME/.claude/agents"

mkdir -p "$SKILLS_DIR" "$AGENTS_DIR"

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

for agent in "$REPO_DIR"/agents/*.md; do
  name="$(basename "$agent")"
  target="$AGENTS_DIR/$name"
  if [ -e "$target" ] && [ ! -L "$target" ]; then
    echo "SKIP $name: $target exists and is not a symlink (resolve manually)"
    continue
  fi
  ln -sfn "$agent" "$target"
  echo "linked agent: $name"
done

chmod +x "$REPO_DIR"/skills/direct-workflow/scripts/*.sh

echo "done. Skills available in every project as /orchestrator-starter, /direct-workflow and /dual-review."
