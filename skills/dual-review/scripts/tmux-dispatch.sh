#!/bin/bash
# Dispatch a prompt to a worker/reviewer CLI in a tmux pane and verify
# submission, recovering from the engine-specific composer states observed in
# practice:
#   - claude: long payloads land as a paste block ("paste again to expand");
#     an extra Enter expands and submits.
#   - codex: a "Create a plan?" hint can swallow the submit Enter; Escape
#     dismisses it, then Enter submits.
#   - codex fresh sessions: an update-available menu ("Update now" preselected,
#     "enter continue · esc skip") blocks the first dispatch; Escape skips it.
#     Enter must never reach it — it would run the preselected update.
#
# Submission is verified by the COMPOSER going clear (the prompt fragment /
# paste placeholder no longer on a composer line), not by pane activity —
# activity alone cannot distinguish "my prompt submitted" from "target was
# already mid-turn" (both engines queue/steer mid-turn input, so a clear
# composer on a busy target still means the message went through).
#
# NOTE: all detection screen-scrapes UI strings of the claude/codex CLIs,
# last checked 2026-12 on claude 2.1.350 and codex 0.174.0 (composer markers
# '❯'/'▌'/'›', paste placeholders, the update menu) — re-verify after CLI
# updates.
#
# Usage: tmux-dispatch.sh <tmux-session> <prompt-text>
# Exit: 0 submitted · 2 still unsubmitted after recovery · 3 unknown state ·
#       4 blocking interstitial needs a human decision · 5 no such session
SESSION=${1:?usage: tmux-dispatch.sh <tmux-session> <prompt>}
PROMPT=${2:?prompt text required}

# Normalize the session arg to '=NAME:' — the only exact-match target form
# valid for BOTH tmux command classes. Bare NAME prefix-matches (a killed
# session's target silently resolves to a longer-named successor); bare
# '=NAME' works for session-taking commands (has-session) but fails on
# pane-taking ones (capture-pane/send-keys: "can't find pane") — tmux 3.2a.
# An arg carrying an explicit window/pane spec is left untouched.
t="${SESSION#=}"; t="${t%:}"
case "$t" in *:*) ;; *) SESSION="=$t:";; esac

tmux has-session -t "$SESSION" 2>/dev/null || { echo "NO SUCH SESSION: $SESSION"; exit 5; }

pane() { tmux capture-pane -t "$SESSION" -p; }
# Activity = pane content changing across a 2s window (a working CLI redraws
# its spinner every second) — UI-string-independent; marker regexes proved
# fragile three distinct ways in practice.
pane_active() {
  local a b
  a=$(pane | md5sum)
  sleep 2
  b=$(pane | md5sum)
  [ "$a" != "$b" ]
}
# First 30 chars identify the prompt on a composer line (grep -F literal).
FRAG=${PROMPT:0:30}

# The composer region is the pane segment between the LAST TWO horizontal
# rules (claude draws: rule / composer / rule / status bar). A bare
# '^❯' grep is NOT enough: claude echoes SUBMITTED messages into the
# transcript with the same '❯' prefix, which reads as still-unsubmitted
# (observed live). Fallback when no rules exist (codex): last 6 lines'
# composer-marker lines only.
comp_region() {
  pane | awk '
    /^─+/ { sep[++n] = NR }
    { line[NR] = $0 }
    END { if (n >= 2) for (i = sep[n-1] + 1; i < sep[n]; i++) print line[i] }'
}

# True iff the composer still carries the prompt fragment or an unexpanded
# paste placeholder.
in_composer() {
  local seg
  seg=$(comp_region)
  [ -n "$seg" ] || seg=$(pane | tail -6 | grep -E '^(❯|▌|›) ')
  [ -n "$seg" ] || return 1
  echo "$seg" | grep -qF "$FRAG" && return 0
  echo "$seg" | grep -q "Pasted text" && return 0
  return 1
}

# Clear a startup interstitial (codex update menu) before dispatching. Its
# own skip key is Escape; Enter would confirm the preselected "Update now".
UPDATE_RE='Update now|Skip until next version'
pre=$(pane)
if echo "$pre" | tail -12 | grep -qE "$UPDATE_RE"; then
  tmux send-keys -t "$SESSION" Escape
  sleep 3
  if pane | tail -12 | grep -qE "$UPDATE_RE"; then
    echo "BLOCKING INTERSTITIAL (update menu did not close on Escape) — decide manually"
    pane | tail -8
    exit 4
  fi
elif echo "$pre" | tail -12 | grep -q "Press enter to continue"; then
  echo "BLOCKING INTERSTITIAL (not the update menu) — decide manually"
  echo "$pre" | tail -8
  exit 4
fi
already_active=0
pane_active && already_active=1

tmux send-keys -t "$SESSION" -l "$PROMPT"
sleep 1
tmux send-keys -t "$SESSION" Enter
sleep 2
# Long payloads land as a paste block; the first Enter may be swallowed.
tmux send-keys -t "$SESSION" Enter
sleep 5

for attempt in 1 2 3; do
  if ! tmux has-session -t "$SESSION" 2>/dev/null; then
    echo "SESSION DIED DURING DISPATCH"
    exit 3
  fi
  if ! in_composer; then
    if pane_active; then
      if [ $already_active -eq 1 ]; then
        echo "SUBMITTED (target was mid-turn; message queued/steered)"
      else
        echo "DISPATCHED (worker active)"
      fi
    else
      echo "SUBMITTED (composer clear; short turn may already have finished)"
    fi
    exit 0
  fi
  p=$(pane)
  if echo "$p" | tail -6 | grep -q "Create a plan?"; then
    # codex plan hint swallows the Enter: dismiss, then submit.
    tmux send-keys -t "$SESSION" Escape
    sleep 1
    tmux send-keys -t "$SESSION" Enter
    sleep 4
    continue
  fi
  if echo "$p" | grep -q "paste again to expand\|Pasted Content"; then
    # Unexpanded paste block: one more Enter expands/submits.
    tmux send-keys -t "$SESSION" Enter
    sleep 4
    continue
  fi
  # Composer still holds the prompt but no known recovery state: brief grace.
  sleep 3
done

if in_composer || pane | grep -q "paste again to expand\|Pasted Content\|Create a plan?"; then
  echo "STILL UNSUBMITTED after recovery attempts"
  pane | tail -6
  exit 2
fi
echo "UNKNOWN STATE — verify manually"
pane | tail -6
exit 3
