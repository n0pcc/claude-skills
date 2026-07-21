---
name: direct-workflow
description: >
  Run the direct orchestration workflow: one orchestrator + one implementation
  worker + dual reviewers, looping brief → implement → dual-review → fix through
  commit-scoped rounds until a full-range convergence sweep returns zero code
  findings; orchestrator-owned gates with junit set-diffs; standing conditional
  merges. Trigger when acting as the
  orchestrator for a workload (kicked by the orchestrator-starter or directly
  by the user with a governing plan document).
---

# Direct Workflow

You are the **orchestrator** for one self-contained workload. The governing
plan document (given by the user or the starter kick) carries the project
parameters: ledger location, workload map, gate commands, baselines, merge
authorizations. This skill carries the workflow itself; the review phase is
executed by invoking the sibling `dual-review` skill (the single normative
home of the review-loop semantics — amend loop behavior there, never here).

## Configuration

`key=value` pairs, read from the plan document's workflow-config block;
direct-invocation args override it. Defaults are the standing setup — an
empty config changes nothing.

| Key | Meaning | Default |
|---|---|---|
| `implementer` | The implementation worker: `engine:model:effort`. Engines: `codex` or `claude` — either way a persistent interactive CLI session in its own tmux pane. | `codex:default:xhigh` |
| `reviewers` | Passed through verbatim to `dual-review` (comma list of `engine:model:effort`, minimum two). | `claude:opus:xhigh,codex:default:xhigh` |

(The orchestrator's own model/effort is fixed at session launch — that key
belongs to `orchestrator-starter`, not here.)

## Roles

- **Orchestrator (you):** owns briefs, finding triage, set-diffs, plan/ledger
  voice, accept/reject decisions, merges. Never implements on the work branch.
- **ONE implementation worker** (per `implementer`): owns ALL implementation
  commits, in its own tmux session dispatched via `scripts/tmux-dispatch.sh`.
  Permission/sandbox mode is the user's call at launch (e.g. bypass modes for
  unattended runs) — ask if the plan doesn't record it. Engine-independent
  rules: never model-switch a worker; wait out session limits. Content-filter
  false positives mid-turn: re-prompt with terse neutral framing (check
  `git status` first); if re-prompting cannot recover the turn, restart the
  session fresh and re-dispatch the brief.
- **TWO reviewers per deliverable**, always both — they reliably find
  near-disjoint defect sets. Reviewer mechanics (engines, dispatch, silence
  directive) live in `dual-review`; this skill only supplies the `reviewers`
  config.

## The loop

1. **Brief** the worker in writing (`templates/fix-brief.md`): scope, explicit
   STOP conditions, verification obligations, "one commit", report location.
   Briefs are contracts; STOP conditions honored are successes, not failures.
2. Worker **implements**; on STOP, triage before any fix: classify each
   surfaced failure as (a) harness/check defect, (b) truth/data defect, or
   (c) product defect — live-probe before concluding. (a)/(b) fix in the
   worktree; (c) gets root cause + repro + fix sketch and its own branch off
   the mainline, never mixed into the workload branch.
3. **Dual review + fix rounds:** invoke the `dual-review` skill over the
   landed, immutable diff and run its loop to the converged (or escalated)
   verdict. Pass EVERY parameter explicitly — never inherit a `dual-review`
   default:
   - `scope=<the deliverable's commit range>`
   - `reviewers=<configured>`
   - `fix=worker:<the implementer's tmux session>` — all fixes land through
     the ONE worker
   - `verify=none` — gates are this skill's own concurrent layer (below);
     a plan may additionally map a focused battery to `verify`
   - `rounds=-1` — the workflow loops until the convergence sweep is clean;
     ping-pong detection still escalates
   - `tag`/`outdir`/`instructions` per the plan's report conventions,
     exclusions, and focus areas
   You remain the triager: verify findings against the code yourself before
   dispatching fixes, and own the ledger and the verdict.
4. **Repeat** per `dual-review`'s scope semantics (commit-scoped iteration
   rounds, ONE full-range convergence sweep, only a zero-finding sweep ends
   the cycle). A converged verdict closes the deliverable; the next brief
   starts the next one.

## Gates

- Orchestrator-owned, launched detached (`setsid nohup ... &`), never awaited
  in-tool. After launch, find the REAL controller PID (`pgrep` the actual
  process, not the launcher's transient pid) and arm
  `scripts/watch-gate.sh <pid> <log>` — it detects stalls (log + worker CPU
  frozen), not just exit.
- Validation is a junit **set-diff** vs the previous accepted baseline
  (`scripts/junit_setdiff.py`) — identity-level, never summary totals.
- Gates run CONCURRENT with review rounds at the same commit. Any code fix
  invalidates the gate → fresh gate at the new tip. Warm re-gates at an
  identical source state are valid evidence.
- Keep parallelism at the project's proven stable level; never raise it on a
  load-bearing gate first.

## Probe policy (symmetric)

Both reviewers may run light scoped live probes (single-item, no mass builds)
even while a bounded-parallelism gate runs. Heavy execution never overlaps a
gate. The worker overlaps a running gate only with non-execution work.

## Merges

Conditional and standing once user-granted: merge exactly when (a) the
full-range convergence sweep returns zero code findings AND (b) the gate at
the merge tip matches
the expected set-diff. Everything outside the granted scope: explicit user ask.
Merge reports call out every accepted-open re-pin and golden/baseline
correction the merge carries.

## Token discipline

Reviewers work SILENTLY — no interim narration, only the final report/verdict.
Worker narration minimal and on-point. Orchestrator interim status terse, pane
captures sparse. Never at the cost of work quality; STOP/error reports,
escalations, and final verdicts keep full evidence. Put the directive in every
brief and review prompt.

## Token economy (structural — both sides)

- **Commit-scoped review rounds.** Normative semantics live in `dual-review`
  (scope semantics): iteration rounds review only the fix delta; fresh-eyes
  full coverage is retained exactly at the convergence sweep. This is what
  keeps the loop affordable — never widen an iteration round's scope "to be
  safe".
- **Orchestrator-run batched batteries.** Fix briefs require the worker to
  implement + run FOCUSED tests only. The expensive verification battery
  (full slices, differentials, N=3, T0, gate runs) is orchestrator-owned:
  wrap the whole sequence in `scripts/run-battery.sh` so it runs detached with
  ONE completion signal, then relay the summary to the worker for its report.
  Same commands, same evidence, no worker turns spent polling.
  This split survives MIXED ladders: when a round interleaves judgment-needing
  legs (evidence regeneration, drift-audit classification) with pure runs, the
  worker gets ONLY the judgment legs — the orchestrator runs the pure legs
  between them and relays. "The ladder is interleaved" never justifies handing
  the whole ladder to the worker. And a worker that does legitimately own a
  long run never polls it in-turn: detach it and end the turn, or hand it
  back — an in-turn wait burns tokens every poll cycle and masks wedged runs
  (a stalled integration replay reads identically to a slow-but-healthy one).
- **One wake-up per phase.** Use `scripts/watch-panes.sh` to watch BOTH
  reviewers with a single watcher; use `run-battery.sh` for a single battery
  notification. Each orchestrator wake-up resends the session context —
  minimize wake-ups, not just words.
- **Effort tiering (worker).** Implementation, probing, and review stay at the
  worker's full effort tier. Orchestrator-designated MECHANICAL-ONLY briefs
  (doc-example fixes, evidence regeneration with zero judgment calls) may run
  at a lower effort tier. Mechanics: effort is SESSION-level — the orchestrator
  launches a separate disposable worker session at the lower tier (config
  override or the CLI's model/effort picker) and dispatches the mechanical
  brief there; the main full-effort worker session is untouched. The brief
  must say so explicitly.
- **Workload boundaries are context resets.** Long orchestrator sessions pay
  for their history on every turn; run each workload in a fresh orchestrator
  session (starter model) with the plan ledger as the only carried context.

## Ledger discipline

The plan's ledger rows are state pointers, not histories: update at every
milestone (dispatch, land, verdicts, gate results, merge), trim closed rows to
outcome + artifact pointers, and write a SHUTDOWN HANDOFF row before any
planned stop. The ledger is the recovery record — a starter or successor
session reconstructs solely from it plus git.

## Operational gotchas (hard-earned)

- tmux paste: long `send-keys` payloads need a second Enter ~2s later; verify
  submission via capture-pane before trusting a dispatch.
- Verify watcher PIDs against `ps -o args=` — launcher pids are transient.
- `%CPU` in `ps` is a lifetime average; use cumulative `TIME` deltas to judge
  whether a process is actually working.
- Use `scripts/watch-pane.sh <session>` for worker/reviewer panes — detects
  idle (done) and interstitials; answer safety-check interstitials with
  "keep waiting", never switch the model.
- Background watchers + task notifications are the pacing mechanism; never
  poll with sleeps in the foreground.
