#!/bin/bash
# Combined watcher for a whole review/work phase: tmux panes AND/OR result
# files. Exits once when ALL targets are done — every session idle and every
# watched file complete — or immediately when ANY session shows a dialog
# needing input. One orchestrator wake-up per phase instead of one per target.
#
# File targets serve headless one-shot reviewers (e.g. `claude -p` writing a
# verdict file). --file <path> is done when the file is non-empty AND its size
# is stable across one poll (guards against waking on a partially flushed
# verdict). --file <path>:<pid> ties the file to its producer: done when the
# producer has exited with output present; producer dead with the file still
# empty is an immediate wake (a one-shot reviewer killed before writing would
# otherwise hang the watcher forever). The :<pid> suffix is recognized only
# when numeric, so plain paths containing ':' still work.
#
# Session busy = the CLI's own interrupt hint in the pane's last 12 lines
# (codex 0.174.0 draws it ~8 lines up, above its composer block); a
# session is idle after IDLE_POLLS consecutive polls without it (same rule as
# direct-workflow/scripts/watch-pane.sh). Pane-content deltas and the "N shell" count are not
# activity signals. Dialog detection matches only the LAST 12 lines of each
# pane, so stale dialog text higher up cannot false-trigger. A --file target
# is only as fresh as the file: move a previous run's file aside first.
#
# Usage: watch-panes.sh [<session>]... [--file <path>[:<pid>]]... [-- poll-seconds idle-polls]
POLL=60
IDLE_POLLS=3
SESSIONS=()
FPATHS=()
FPIDS=()
while [ $# -gt 0 ]; do
  case "$1" in
    --)
      POLL=${2:-60}
      IDLE_POLLS=${3:-3}
      break
      ;;
    --file)
      spec=${2:?--file requires a path}
      pid=${spec##*:}
      if [ "$pid" != "$spec" ] && printf '%s' "$pid" | grep -qE '^[0-9]+$'; then
        FPATHS+=("${spec%:*}"); FPIDS+=("$pid")
      else
        FPATHS+=("$spec"); FPIDS+=("")
      fi
      shift 2
      ;;
    *)
      # Normalize to '=NAME:' — exact-match, valid for both session- and
      # pane-taking commands (bare NAME prefix-matches; bare '=NAME' fails
      # on capture-pane — tmux 3.2a). Explicit window/pane specs pass through.
      t="${1#=}"; t="${t%:}"
      case "$t" in *:*) SESSIONS+=("$1");; *) SESSIONS+=("=$t:");; esac
      shift
      ;;
  esac
done
[ $(( ${#SESSIONS[@]} + ${#FPATHS[@]} )) -gt 0 ] || {
  echo "usage: watch-panes.sh [<session>]... [--file <path>[:<pid>]]... [-- poll idle-polls]"; exit 64; }

PROMPT_RE='do you want|\(y/n\)|usage limit|rate limit|keep waiting|Press enter to continue|Update now'
BUSY_RE='esc to interrupt'

declare -A idle
declare -A fsize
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
    # Busy = the CLI's own interrupt hint ("N shell" is not one — a done
    # worker can keep a leaked shell); pane-content deltas are not a signal (claude rotates status-bar hints
    # while idle — see direct-workflow/scripts/watch-pane.sh).
    if printf '%s' "$pane" | tail -12 | grep -qiE "$BUSY_RE"; then
      idle[$s]=0
      all_done=0
    else
      idle[$s]=$(( ${idle[$s]} + 1 ))
      [ "${idle[$s]}" -lt "$IDLE_POLLS" ] && all_done=0
    fi
  done
  for i in "${!FPATHS[@]}"; do
    f=${FPATHS[$i]}
    fpid=${FPIDS[$i]}
    size=$(stat -c %s "$f" 2>/dev/null || echo 0)
    if [ -n "$fpid" ]; then
      if kill -0 "$fpid" 2>/dev/null; then
        all_done=0
      elif [ "$size" -eq 0 ]; then
        echo "FILE TARGET DEAD: producer $fpid gone, $f still empty"
        exit 1
      fi
    else
      if [ "$size" -eq 0 ] || [ "${fsize[$i]:-x}" != "$size" ]; then
        all_done=0
      fi
    fi
    fsize[$i]=$size
  done
  if [ $all_done -eq 1 ]; then
    echo "ALL TARGETS DONE (sessions: ${SESSIONS[*]:-none}; files: ${FPATHS[*]:-none})"
    for s in "${SESSIONS[@]}"; do
      echo "=== $s (tail) ==="
      tmux capture-pane -t "$s" -p -S -60 | grep -vE '^\s*$' | tail -35
    done
    for f in "${FPATHS[@]}"; do
      echo "=== $f ($(wc -c < "$f") bytes)"
    done
    exit 0
  fi
  sleep "$POLL"
done
