#!/bin/bash
# Dispatch a prompt to a worker/reviewer CLI in a tmux pane, handling the
# pasted-content double-Enter gotcha, and verify submission.
#
# Usage: tmux-dispatch.sh <tmux-session> <prompt-text>
SESSION=${1:?usage: tmux-dispatch.sh <tmux-session> <prompt>}
PROMPT=${2:?prompt text required}

tmux send-keys -t "$SESSION" -l "$PROMPT"
sleep 1
tmux send-keys -t "$SESSION" Enter
sleep 2
# Long payloads land as a paste block; the first Enter may be swallowed.
tmux send-keys -t "$SESSION" Enter
sleep 5

pane=$(tmux capture-pane -t "$SESSION" -p)
if echo "$pane" | grep -qE 'Working \(|esc to interrupt|· [↓↑] |[a-zA-Z]… \([0-9]+s'; then
  echo "DISPATCHED (worker active)"
  exit 0
fi
if echo "$pane" | grep -q "paste again to expand\|Pasted Content"; then
  echo "WARNING: prompt may be sitting unsubmitted in the composer"
  echo "$pane" | tail -6
  exit 2
fi
echo "UNKNOWN STATE — verify manually"
echo "$pane" | tail -6
exit 3
