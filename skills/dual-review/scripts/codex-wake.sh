#!/bin/bash
# Run a long job detached and wake a Codex session ONCE when it ends, instead
# of the agent polling it. The agent ends its turn after launching this.
#
# Usage: codex-wake.sh --thread <id> [--resume [--resume-args "<flags>"]]
#                      [--message <text>] [--log <file>] -- <command...>
#   interactive (TUI) session: `codex queue` — the session resumes by itself.
#   headless `codex exec` thread (--resume): the exec process has exited, so
#   the wake is `codex exec resume <id> <flags> "<message>"`, which also
#   delivers anything queued meanwhile.
# The message gets "rc=<n> log=<file>" appended. Launch it detached:
#   setsid nohup codex-wake.sh ... -- <cmd> >/dev/null 2>&1 < /dev/null &
THREAD=""; RESUME=0; RESUME_ARGS=""; MSG="job finished"; LOG=""
while [ $# -gt 0 ]; do
  case "$1" in
    --thread) THREAD=$2; shift 2;;
    --resume) RESUME=1; shift;;
    --resume-args) RESUME_ARGS=$2; shift 2;;
    --message) MSG=$2; shift 2;;
    --log) LOG=$2; shift 2;;
    --) shift; break;;
    *) echo "codex-wake.sh: unknown option $1" >&2; exit 2;;
  esac
done
[ -n "$THREAD" ] && [ $# -gt 0 ] || { echo "usage: codex-wake.sh --thread <id> [--resume] [--message <text>] [--log <file>] -- <command...>" >&2; exit 2; }
[ -n "$LOG" ] || LOG=$(mktemp /tmp/codex-wake.XXXXXX.log)
# Absolute, so the .wake redirection works from any cwd. The resume runs in
# the cwd this script was launched from (the agent's worktree): codex exec
# resume takes its workspace from the cwd.
LOG=$(realpath -m -- "$LOG")
# A missing log directory would make both redirections fail: bash then skips
# the job AND the wake, silently.
mkdir -p -- "$(dirname -- "$LOG")"
"$@" > "$LOG" 2>&1 < /dev/null; RC=$?
FULL="$MSG rc=$RC log=$LOG"
if [ $RESUME -eq 1 ]; then
  codex exec resume "$THREAD" $RESUME_ARGS "$FULL" >> "$LOG.wake" 2>&1 < /dev/null
else
  codex queue --thread "$THREAD" --message "$FULL" >> "$LOG.wake" 2>&1 < /dev/null
fi
