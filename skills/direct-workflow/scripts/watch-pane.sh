#!/bin/bash
# Watch a tmux pane running a worker/reviewer CLI (codex or claude).
# Exits when: a prompt/interstitial needs input, the pane is idle for
# IDLE_POLLS consecutive polls (worker done), or the session disappears.
#
# Busy = the CLI's own interrupt hint ("esc to interrupt", claude and codex
# alike) in the pane's last 12 lines — claude puts it on its last line, codex
# 0.174.0 ~8 lines up, above its composer block (2026-12); idle = absent for
# IDLE_POLLS consecutive polls.
# The "N shell" status-bar count is NOT a busy signal: a worker waiting on a
# tracked shell mid-turn still shows the interrupt hint, while a finished
# worker can keep a leaked shell in its status bar forever. Pane-content deltas are NOT an
# activity signal: an idle claude pane keeps changing (the status bar rotates
# hints on its own cadence), so a delta-based watcher never settled and the
# orchestrator was woken by the user three times in one unit. Spinner/elapsed
# marker regexes are likewise not used (they false-idled three ways before).
#
# Usage: watch-pane.sh <tmux-session> [poll-seconds] [idle-polls]
SESSION=${1:?usage: watch-pane.sh <tmux-session> [poll-seconds] [idle-polls]}
POLL=${2:-60}
IDLE_POLLS=${3:-3}

# Normalize to '=NAME:' — exact-match, valid for both session- and
# pane-taking commands (bare NAME prefix-matches; bare '=NAME' fails on
# capture-pane — tmux 3.2a). Explicit window/pane specs pass through.
t="${SESSION#=}"; t="${t%:}"
case "$t" in *:*) ;; *) SESSION="=$t:";; esac

# Dialog markers. Deliberately narrow: status bars ("bypass permissions on")
# must not match.
PROMPT_RE='do you want|\(y/n\)|usage limit|rate limit|keep waiting|Press enter to continue|Update now'

BUSY_RE='esc to interrupt'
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
  if printf '%s' "$pane" | tail -12 | grep -qiE "$BUSY_RE"; then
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
