# claude-skills — orchestration workflows for Claude Code

Reusable, project-agnostic workflows for running long multi-workload
engineering efforts with Claude Code, a single implementation worker, and a
dual-review convergence loop. Packaged as user-level Claude Code skills.

## Contents

| Path | What it is |
|---|---|
| `skills/orchestrator-starter/` | Supervisor role: starts/monitors/restarts orchestrator sessions. Never writes, never designs. |
| `skills/direct-workflow/` | The orchestrator loop: brief → implement → dual-review → fix in commit-scoped rounds until a full-range convergence sweep finds zero code findings; detached stall-watched gates with junit set-diffs; standing conditional merges. Configurable implementer engine/model/effort; the review phase runs by invoking `dual-review`. |
| `skills/direct-workflow/scripts/` | Hardened operational scripts: pane watcher, stall-detecting gate watcher, junit set-diff, tmux dispatch with paste-gotcha handling. |
| `skills/direct-workflow/templates/` | Fix-brief skeleton and the starter kick-message template. |
| `skills/dual-review/` | The dual-review → verify → fix loop over a configurable scope (commit range / folder / working diff), per-reviewer engine/model/effort config, optional detached verify-command evidence hook, rejected-findings ledger, bounded (or `rounds=-1` unbounded) rounds. Single normative home of the review-loop semantics; runs standalone or inside `direct-workflow`. |
| `agents/opus-reviewer.md` | Claude-side reviewer agent definition (Opus; intended effort xhigh — see the note inside). |

## Install (per VM)

```sh
git clone <this-repo> ~/claude-skills
~/claude-skills/install.sh
```

Symlinks the skills into `~/.claude/skills/` and the agent into
`~/.claude/agents/` (user scope — available in every project). Update with
`git pull`; symlinks track the repo.

## Prerequisites

- `tmux`
- Claude Code CLI (`claude`) — orchestrators and the Claude-side reviewer run
  as CLI sessions in tmux; pick the permission mode at launch
- The implementation worker's CLI (e.g. codex), configured with the chosen
  worker model; workers run in their own tmux sessions
- A per-project governing **plan document** with a durable ledger — the
  skills are project-agnostic and take the plan file as their argument

## Usage

Supervisor session (typically Opus, high effort):

```
/orchestrator-starter <plan-file>
```

Orchestrator session (most capable model, high effort), kicked by the starter
or run directly:

```
/direct-workflow <plan-file>
```

Project-specific parameters (workload map, gate commands, baselines, merge
authorizations, pause boundaries) live in the plan document, not here. So does
the optional workflow-config block (`key=value` lines; defaults = the standing
setup):

```
orchestrator=fable:high                        # applied by the starter at launch
implementer=codex:default:xhigh                # or claude:<model>:<effort>
reviewers=claude:opus:xhigh,codex:default:xhigh
```

Standalone dual review (any session, no plan document needed):

```
/dual-review scope=master..HEAD tag=featx verify="pytest test/ -k featx"
/dual-review scope=src/ fix=none                    # report-only, no fix loop
/dual-review scope=worktree rounds=3 fix=worker:codex-w1 \
    reviewers=claude:opus:xhigh,claude:sonnet:high  # both reviewers Claude-side
/dual-review scope=repo outdir=reviews/ \
    instructions="correctness only; exclude test/golden/"
```

## Design notes

- Orchestrators are full CLI sessions in tmux, never subagents — subagent
  background tasks die at turn end, and the workflow depends on detached
  gates/watchers.
- The review loop iterates commit-scoped rounds; a zero-finding round triggers
  ONE full-range convergence sweep, and only a zero-finding sweep closes the
  loop — a sweep that finds anything sends the loop back to fixing. No round is
  "final" ex ante; all rounds run at the same effort.
- `dual-review` is the single normative home of the review-loop semantics;
  `direct-workflow` invokes it with every parameter passed explicitly (fixes
  through the one worker, `rounds=-1`, gates kept as its own concurrent
  layer). Amend loop behavior in `dual-review` only.
- Gate validation is identity-level (junit set-diff), never summary totals.
- The plan's ledger is the recovery record: updated at every milestone,
  SHUTDOWN HANDOFF before planned stops.
