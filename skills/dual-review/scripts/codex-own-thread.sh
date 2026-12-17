#!/bin/bash
# Print the Codex thread id of the session whose cwd is $1 (default: $PWD):
# the newest rollout whose session_meta.cwd matches. A Codex agent runs this
# to learn its own thread id for codex-wake.sh.
CWD=${1:-$PWD}
for f in $(ls -t "${CODEX_HOME:-$HOME/.codex}"/sessions/*/*/*/rollout-*.jsonl 2>/dev/null | head -50); do
  if head -1 "$f" | grep -q "\"cwd\":\"$CWD\""; then
    head -1 "$f" | grep -oE '"session_id":"[0-9a-f-]{36}"' | head -1 | cut -d'"' -f4
    exit 0
  fi
done
echo "no rollout with cwd $CWD" >&2; exit 1
