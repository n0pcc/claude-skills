#!/bin/bash
# Launch a long-running command detached and record its REAL pid.
#
# Why this exists: `setsid nohup cmd &` leaves you guessing at the pid. `$!` is
# the transient setsid wrapper, and `pgrep -f <pattern>` reliably matches the
# harness's own `bash -c ...` tool-call wrapper (whose argv embeds the very
# command string you searched for) — arming a watcher on either yields an
# instant false "process exited". Here the pidfile is written by the shell that
# then EXECs the command, so the recorded pid IS the command.
#
# Usage: launch-detached.sh <pidfile> <logfile> <command...>
# Prints the real pid on stdout. Arm watchers on that value.
PIDFILE=${1:?usage: launch-detached.sh <pidfile> <logfile> <command...>}
LOGFILE=${2:?logfile required}
shift 2
[ $# -gt 0 ] || { echo "command required" >&2; exit 64; }

: > "$PIDFILE"
# printf %q each argument so the exec'd command line survives re-quoting.
cmd=$(printf '%q ' "$@")
setsid nohup bash -c 'echo $$ > "$0"; exec bash -c "$1"' "$PIDFILE" "$cmd" \
  > "$LOGFILE" 2>&1 &

for _ in 1 2 3 4 5 6 7 8 9 10; do
  pid=$(cat "$PIDFILE" 2>/dev/null)
  [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null && { echo "$pid"; exit 0; }
  sleep 1
done
echo "FAILED to capture pid (see $LOGFILE)" >&2
exit 1
