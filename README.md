# claude-skills — orchestration workflows for Claude Code

Reusable, project-agnostic workflows for running long multi-workload
engineering efforts with Claude Code, a single implementation worker, and a
dual-review convergence loop. Packaged as user-level Claude Code skills.

## Contents

| Path | What it is |
|---|---|
| `skills/direct-workflow/` | The orchestrator loop: brief → implement → dual-review → fix in commit-scoped rounds until a clean full-scope round (round 1 or the convergence sweep) finds zero behavior findings; detached stall-watched gates with junit set-diffs; merge-ready PRs that the user merges. Configurable implementer engine/model/effort; the review phase runs by invoking `dual-review`. |
| `skills/direct-workflow/scripts/` | Gate scripts: detached launch with the real pid, stall-detecting gate watcher, worker-pane watcher, junit set-diff. |
| `skills/direct-workflow/templates/` | Fix-brief and readout-brief skeletons. |
| `skills/dual-review/` | Dual review of a scope (commit range / folder / working diff / repo): two reviewers, every finding verified, then reported for the user's accept/reject (default `fix=none`); optional fix loop with a verify-command hook, rejected-findings ledger and `rounds` cap. Single normative home of the review-loop semantics; runs standalone or inside `direct-workflow`. |
| `skills/dual-review/scripts/` | Scripts both skills use: tmux dispatch with paste-gotcha handling, combined pane/file watcher, codex wake-up, detached test battery. |

## Install (per VM)

```sh
git clone <this-repo> ~/claude-skills
~/claude-skills/install.sh
```

Symlinks the skills into `~/.claude/skills/` (user scope — available in every
project). Update with `git pull`; symlinks track the repo.

## Prerequisites

- `dual-review`: Claude Code CLI (`claude`), plus the codex CLI (`codex`)
  for the default second reviewer. Both reviewers run headless (`claude -p`,
  `codex exec`); no tmux, no plan document — it takes `key=value` args.
- `direct-workflow` additionally needs:
  - `tmux` — the orchestrator and the worker run as CLI sessions in tmux
  - the implementation worker's CLI (e.g. codex), configured with the chosen
    worker model
  - a per-project governing **plan document** with a durable ledger — the
    skill is project-agnostic and takes the plan file as its argument

## Usage

Orchestrator session (most capable model, high effort):

```
/direct-workflow <plan-file>
```

Project-specific parameters (workload map, gate commands, baselines, merge
authorizations, pause boundaries) live in the plan document, not here. So does
the optional workflow-config block (`key=value` lines; defaults = the standing
setup):

```
implementer=codex:default:xhigh                # or claude:<model>:<effort>
reviewers=<engine:model:effort,...>            # default: dual-review's
```

Standalone dual review (any session, no plan document needed):

```
/dual-review scope=master..HEAD tag=featx           # report first; you accept/reject
/dual-review scope=src/ fix=self verify="pytest test/ -k featx"   # fix loop
/dual-review scope=worktree rounds=3 fix=self \
    reviewers=claude:opus:xhigh,claude:sonnet:high  # both reviewers Claude-side
/dual-review scope=repo outdir=reviews/ \
    instructions="correctness only; exclude test/golden/"
```

## Design notes

- Orchestrators are full CLI sessions in tmux, never subagents — subagent
  background tasks die at turn end, and the workflow depends on detached
  gates/watchers.
- Review rounds after a fix cover only the fix delta (or, for `scope=worktree`,
  the touched files); a clean one triggers ONE full-scope convergence sweep.
  Under the default `fix=none` nothing runs unasked: after fixes you are told
  what landed and asked whether to review, and the sweep is offered. A clean
  full-scope round (round 1 or the sweep) closes the loop. All rounds run at
  the same effort.
- `dual-review` is the single normative home of the review-loop semantics;
  `direct-workflow` invokes it with every parameter passed explicitly (fixes
  through the one worker, `rounds=-1`, gates kept as its own concurrent
  layer). Amend loop behavior in `dual-review` only.
- Gate validation is identity-level (junit set-diff), never summary totals.
- The plan's ledger is the recovery record: updated at every milestone,
  SHUTDOWN HANDOFF before planned stops.
