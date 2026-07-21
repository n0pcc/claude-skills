#!/bin/bash
# Run a verification battery (a sequence of commands) as ONE detached unit with
# ONE completion signal — instead of one watcher/notification per run.
#
# Usage: run-battery.sh <summary-file> <cmd1> [cmd2] [cmd3] ...
# Each command runs sequentially; stdout/stderr go to <summary-file>.d/NN.log.
# The summary file gets one PASS/FAIL line per command plus exit codes.
# Exit code: 0 if all commands succeeded, 1 otherwise.
#
# Launch via the harness's background mechanism (or arm watch-gate.sh on this
# script's PID) so the orchestrator gets a single wake-up for the whole battery.
set -u
SUMMARY=${1:?usage: run-battery.sh <summary-file> <cmd...>}
shift
LOGDIR="${SUMMARY}.d"
mkdir -p "$LOGDIR"
: > "$SUMMARY"

overall=0
i=0
for cmd in "$@"; do
  i=$((i + 1))
  log="$LOGDIR/$(printf '%02d' "$i").log"
  start=$(date +%s)
  bash -c "$cmd" > "$log" 2>&1
  rc=$?
  dur=$(( $(date +%s) - start ))
  if [ $rc -eq 0 ]; then
    echo "PASS [$i] rc=0 ${dur}s: $cmd" >> "$SUMMARY"
  else
    echo "FAIL [$i] rc=$rc ${dur}s: $cmd (log: $log)" >> "$SUMMARY"
    overall=1
  fi
done

echo "---" >> "$SUMMARY"
echo "BATTERY $([ $overall -eq 0 ] && echo PASSED || echo FAILED) ($i commands)" >> "$SUMMARY"
cat "$SUMMARY"
exit $overall
