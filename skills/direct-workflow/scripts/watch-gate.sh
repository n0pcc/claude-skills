#!/bin/bash
# Watch a detached test-gate process with STALL detection, not just exit.
# A stall = log size AND child-process cumulative CPU time frozen for
# STALL_MIN consecutive minutes while the process is still alive (the
# hung-at-99% failure mode a liveness-only watcher never catches).
#
# Work delegated to a CONTAINER runtime is not in the controller's process
# tree (container processes are children of containerd, not of us), so a
# docker-backed build step reads as frozen log + frozen CPU. GATE_EXTRA_CPU
# (env, default 'containerd|dockerd') is a pgrep -f pattern whose matching
# processes' CPU also counts as activity; set to '' to disable. Deliberately
# long-lived daemons only: matching short-lived build processes (wine, qemu,
# cl) makes the term churn on pid turnover, so it never freezes and would
# MASK a genuine stall. Residual limitation: one long container build can
# still freeze all three terms — arm docker-heavy batteries with a larger
# stall-minutes value rather than trusting the default.
#
# Usage: watch-gate.sh <controller-pid> <log-file> [stall-minutes]
# Verify <controller-pid> is the REAL controller (ps -o args= -p <pid>)
# before arming — launcher pids are transient (a `setsid` wrapper pid dies
# immediately and the watcher would report an instant false exit).
PID=${1:?usage: watch-gate.sh <controller-pid> <log-file> [stall-minutes]}
LOG=${2:?log file required}
STALL_MIN=${3:-15}
MEMLOG="${LOG%.log}.memsamples"

# Cumulative CPU (seconds) of PID plus ALL descendants. Direct children alone
# miss the real workers when the controller wraps them (`bash -c "a && b"`
# keeps the wrapper as the child and the actual run as a grandchild — a
# dual-review/scripts/run-battery.sh compound leg would read as 0 CPU and false-stall).
tree_cpu() {
  local pids="$1" all=""
  while [ -n "$pids" ]; do
    all="$all $pids"
    pids=$(ps -o pid= --ppid "$(echo "$pids" | tr ' ' ',')" 2>/dev/null | tr '\n' ' ' | tr -s ' ')
    pids=$(echo "$pids" | sed 's/^ *//;s/ *$//')
  done
  all=$(echo "$all" | sed 's/^ *//;s/ *$//')
  ps -o time= -p "$(echo "$all" | tr ' ' ',')" 2>/dev/null | awk '{
    n=split($1,a,":"); d=0
    if (a[1] ~ /-/) { split(a[1],b,"-"); d=b[1]; a[1]=b[2] }
    if (n==3) s+=d*86400+a[1]*3600+a[2]*60+a[3]; else s+=a[1]*60+a[2]
  } END {printf "%d", s}'
}

frozen=0
last_fp=""
while kill -0 "$PID" 2>/dev/null; do
  echo "$(date +%H:%M:%S) $(free -m | awk '/^Mem:/ {print "used="$3"M avail="$7"M"}')" >> "$MEMLOG"
  extra=""
  if [ -n "${GATE_EXTRA_CPU-containerd|dockerd}" ]; then
    ep=$(pgrep -f "${GATE_EXTRA_CPU-containerd|dockerd}" 2>/dev/null | tr '\n' ' ')
    [ -n "$ep" ] && extra=$(tree_cpu "$ep")
  fi
  fp="$(stat -Lc %s "$LOG" 2>/dev/null):$(tree_cpu "$PID"):$extra"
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
# Cap the memory-sample sidecar (kept for OOM forensics, not unbounded).
if [ -f "$MEMLOG" ]; then
  tail -120 "$MEMLOG" > "$MEMLOG.tmp" && mv "$MEMLOG.tmp" "$MEMLOG"
fi
echo "GATE PROCESS EXITED"
tail -8 "$LOG"
