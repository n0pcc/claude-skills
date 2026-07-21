#!/bin/bash
# Combined watcher for MULTIPLE tmux panes (e.g. both reviewers of a dual
# review): exits once when ALL sessions are idle, or immediately when ANY
# session shows a dialog needing input — one orchestrator wake-up per phase
# instead of one per session.
#
# Dialog detection matches only the LAST 12 lines of each pane, so stale
# error text higher in the pane cannot false-trigger.
#
# Usage: watch-panes.sh <session1> [session2] ... [-- poll-seconds idle-polls]
POLL=60
IDLE_POLLS=3
SESSIONS=()
while [ $# -gt 0 ]; do
  if [ "$1" = "--" ]; then
    POLL=${2:-60}
    IDLE_POLLS=${3:-3}
    break
  fi
  SESSIONS+=("$1")
  shift
done
[ ${#SESSIONS[@]} -gt 0 ] || { echo "usage: watch-panes.sh <session...> [-- poll idle-polls]"; exit 64; }

ACTIVE_RE='Working \(|esc to interrupt|· [↓↑] |[a-zA-Z]… \([0-9]+s'
PROMPT_RE='do you want|\(y/n\)|usage limit|rate limit|keep waiting|Press enter to continue'

declare -A idle
for s in "${SESSIONS[@]}"; do idle[$s]=0; done

while true; do
  all_done=1
  for s in "${SESSIONS[@]}"; do
    if ! tmux has-session -t "$s" 2>/dev/null; then
      echo "SESSION GONE: $s"
      exit 1
    fi
    pane=$(tmux capture-pane -t "$s" -p)
    if echo "$pane" | tail -12 | grep -qiE "$PROMPT_RE"; then
      echo "PROMPT/INTERSTITIAL DETECTED in $s"
      echo "$pane" | tail -25
      exit 0
    fi
    if echo "$pane" | grep -qE "$ACTIVE_RE"; then
      idle[$s]=0
      all_done=0
    else
      idle[$s]=$(( ${idle[$s]} + 1 ))
      [ "${idle[$s]}" -lt "$IDLE_POLLS" ] && all_done=0
    fi
  done
  if [ $all_done -eq 1 ]; then
    echo "ALL SESSIONS IDLE (${SESSIONS[*]})"
    for s in "${SESSIONS[@]}"; do
      echo "=== $s (tail) ==="
      tmux capture-pane -t "$s" -p -S -60 | grep -vE '^\s*$' | tail -35
    done
    exit 0
  fi
  sleep "$POLL"
done
