#!/bin/bash
# Run a verification battery (a sequence of commands) as ONE detached unit with
# ONE completion signal — instead of one watcher/notification per run.
#
# Usage: run-battery.sh <summary-file> <cmd1> [cmd2] [cmd3] ...
# Each command runs sequentially; stdout/stderr go to <summary-file>.d/NN.log.
# The summary file gets one PASS/FAIL line per command plus exit codes.
#
# A command prefixed with "? " (question mark + space) declares that a nonzero
# exit is expected and informational — e.g. a differential or baseline compare
# whose nonzero rc CARRIES the drift being classified. Such legs are reported
# as "INFO" instead of "FAIL" and do not fail the battery; the leg log is
# still the classification input.
#
# Exit code: 0 if all non-"?" commands succeeded, 1 otherwise.
#
# BATTERY_LEG_TIMEOUT=<secs> (env, optional) bounds each leg; a timed-out leg
# is reported TIMEOUT rc=124 and fails the battery even if "?"-prefixed.
#
# Launch via the harness's background mechanism (or arm the sibling skill's
# direct-workflow/scripts/watch-gate.sh on this
# script's PID) so the orchestrator gets a single wake-up for the whole
# battery. For stall detection, point that watch-gate.sh at <summary-file>.d/current.log
# — a stable symlink this script repoints to the active leg's log (the summary
# file itself is only written BETWEEN legs and would read as a stall).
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
  expected_nonzero=0
  if [ "${cmd:0:2}" = "? " ]; then
    expected_nonzero=1
    cmd=${cmd:2}
  fi
  log="$LOGDIR/$(printf '%02d' "$i").log"
  err="$LOGDIR/$(printf '%02d' "$i").err"
  ln -sfn "$(basename "$log")" "$LOGDIR/current.log"   # relative to LOGDIR
  start=$(date +%s)
  # stdout and stderr are kept SEPARATE: merging them into one descriptor has
  # correlated with native-extension test runs dying early with truncated
  # output, and a separate stream also preserves crash text a killed process
  # would otherwise lose inside stdout's buffer.
  if [ -n "${BATTERY_LEG_TIMEOUT:-}" ] && [ "${BATTERY_LEG_TIMEOUT}" != "0" ]; then
    timeout "$BATTERY_LEG_TIMEOUT" bash -c "$cmd" > "$log" 2> "$err"
  else
    bash -c "$cmd" > "$log" 2> "$err"
  fi
  rc=$?
  dur=$(( $(date +%s) - start ))
  if [ $rc -eq 124 ] && [ -n "${BATTERY_LEG_TIMEOUT:-}" ]; then
    # A timeout is a genuine failure even on an expected-nonzero leg.
    echo "TIMEOUT [$i] rc=124 ${dur}s (>${BATTERY_LEG_TIMEOUT}s): $cmd (log: $log)" >> "$SUMMARY"
    overall=1
  elif [ $rc -eq 0 ]; then
    if [ $expected_nonzero -eq 1 ]; then
      echo "PASS [$i] rc=0 ${dur}s: $cmd (NOTE: leg declared expected-nonzero but returned 0 — verify the no-drift outcome is intended)" >> "$SUMMARY"
    else
      echo "PASS [$i] rc=0 ${dur}s: $cmd" >> "$SUMMARY"
    fi
  elif [ $expected_nonzero -eq 1 ]; then
    echo "INFO [$i] rc=$rc ${dur}s (expected-nonzero): $cmd (log: $log)" >> "$SUMMARY"
  else
    echo "FAIL [$i] rc=$rc ${dur}s: $cmd (log: $log)" >> "$SUMMARY"
    overall=1
  fi
done

echo "---" >> "$SUMMARY"
echo "BATTERY $([ $overall -eq 0 ] && echo PASSED || echo FAILED) ($i commands)" >> "$SUMMARY"
cat "$SUMMARY"
exit $overall
