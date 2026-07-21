#!/bin/bash
# Watch a tmux pane running a worker/reviewer CLI (codex or claude).
# Exits when: a prompt/interstitial needs input, the pane is idle for
# IDLE_POLLS consecutive polls (worker done), or the session disappears.
#
# Usage: watch-pane.sh <tmux-session> [poll-seconds] [idle-polls]
SESSION=${1:?usage: watch-pane.sh <tmux-session> [poll-seconds] [idle-polls]}
POLL=${2:-60}
IDLE_POLLS=${3:-3}

# Activity markers: codex ("Working (", "esc to interrupt") and claude CLI
# (token counter "· ↓/↑", spinner "… (Ns").
ACTIVE_RE='Working \(|esc to interrupt|· [↓↑] |[a-zA-Z]… \([0-9]+s'
# Dialog markers. Deliberately narrow: status bars ("bypass permissions on")
# must not match.
PROMPT_RE='do you want|\(y/n\)|usage limit|rate limit|keep waiting|Press enter to continue'

idle=0
while true; do
  if ! tmux has-session -t "$SESSION" 2>/dev/null; then
    echo "SESSION GONE"
    exit 1
  fi
  pane=$(tmux capture-pane -t "$SESSION" -p)
  # Dialogs match only the last 12 lines — stale error text higher in the
  # pane must not false-trigger.
  if echo "$pane" | tail -12 | grep -qiE "$PROMPT_RE"; then
    echo "PROMPT/INTERSTITIAL DETECTED"
    echo "$pane" | tail -30
    exit 0
  fi
  if echo "$pane" | grep -qE "$ACTIVE_RE"; then
    idle=0
  else
    idle=$((idle + 1))
    if [ "$idle" -ge "$IDLE_POLLS" ]; then
      echo "IDLE (worker appears done)"
      tmux capture-pane -t "$SESSION" -p -S -60 | grep -vE '^\s*$' | tail -40
      exit 0
    fi
  fi
  sleep "$POLL"
done
