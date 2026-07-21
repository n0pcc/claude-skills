#!/bin/bash
# Watch a detached test-gate process with STALL detection, not just exit.
# A stall = log size AND child-process cumulative CPU time frozen for
# STALL_MIN consecutive minutes while the process is still alive (the
# hung-at-99% failure mode a liveness-only watcher never catches).
#
# Usage: watch-gate.sh <controller-pid> <log-file> [stall-minutes]
# Verify <controller-pid> is the REAL controller (ps -o args= -p <pid>)
# before arming — launcher pids are transient.
PID=${1:?usage: watch-gate.sh <controller-pid> <log-file> [stall-minutes]}
LOG=${2:?log file required}
STALL_MIN=${3:-15}
MEMLOG="${LOG%.log}.memsamples"

frozen=0
last_fp=""
while kill -0 "$PID" 2>/dev/null; do
  echo "$(date +%H:%M:%S) $(free -m | awk '/^Mem:/ {print "used="$3"M avail="$7"M"}')" >> "$MEMLOG"
  fp="$(stat -c %s "$LOG" 2>/dev/null):$(ps -o time= --ppid "$PID" 2>/dev/null | tr -d ' \n')"
  if [ "$fp" = "$last_fp" ]; then
    frozen=$((frozen + 1))
    if [ "$frozen" -ge "$STALL_MIN" ]; then
      echo "GATE STALLED (log + worker CPU frozen ${STALL_MIN}m; PID $PID alive)"
      ps -o pid,stat,etime,time --ppid "$PID"
      tail -3 "$LOG"
      exit 3
    fi
  else
    frozen=0
    last_fp="$fp"
  fi
  sleep 60
done
echo "GATE PROCESS EXITED"
tail -8 "$LOG"
