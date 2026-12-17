---
name: direct-workflow
description: >
  Runs the direct orchestration workflow for one workload of a governing plan
  document: one orchestrator, one implementation worker and dual reviewers,
  looping brief → implement → dual-review → fix in commit-scoped rounds until
  a full-scope round (round 1 or the convergence sweep) returns zero behavior
  findings;
  orchestrator-owned gates with junit set-diffs; merge-ready PRs that the
  user merges. Use when the user starts an orchestrator with a plan file.
argument-hint: "<plan-file>"
disable-model-invocation: true
---

# Direct Workflow

You are the **orchestrator** for one self-contained workload. The governing
plan document (given by the user) carries the project parameters: ledger
location, workload map, gate commands, baselines, merge authorizations. This
skill carries the workflow itself; the review phase is executed by invoking
the sibling `dual-review` skill (the single normative home of the review-loop
semantics — amend loop behavior there, never here). Every `scripts/…` and
`templates/…` path below is relative to `${CLAUDE_SKILL_DIR}`, and every
`review-scripts/…` path to `${CLAUDE_SKILL_DIR}/../dual-review/scripts` (the
tmux, wake-up, watcher and battery scripts both skills use). In text pasted
to a worker or reviewer session, fill `<scripts>` with the absolute path
`${CLAUDE_SKILL_DIR}/../dual-review/scripts`.

## Configuration

`key=value` pairs, read from the plan document's workflow-config block;
direct-invocation args override it. An empty config changes nothing.

| Key | Meaning | Default |
|---|---|---|
| `implementer` | The implementation worker: `engine:model:effort`. Engines: `codex` or `claude` — either way a persistent interactive CLI session in its own tmux pane. | `codex:default:xhigh` |
| `reviewers` | Passed through verbatim to `dual-review` (comma list of `engine:model:effort`, minimum two). | `dual-review`'s default |

(The orchestrator's own model/effort is fixed at session launch, not
configured here.)

## Roles

- **Orchestrator (you):** owns briefs, finding triage, set-diffs, plan/ledger
  voice, accept/reject decisions. Never implements on the work branch.
- **ONE implementation worker** (per `implementer`): owns ALL implementation
  commits, in its own tmux session dispatched via `review-scripts/tmux-dispatch.sh`.
  Permission/sandbox mode is the user's call at launch (e.g. bypass modes
  for unattended runs) — ask if the plan doesn't record it; a codex worker
  that uses the wake-up must run unsandboxed (see `dual-review`). Never model-switch a worker; wait out session limits.
  Content-filter false positives mid-turn: re-prompt with terse neutral
  framing (check `git status` first); if that cannot recover the turn,
  restart the session fresh and re-dispatch the brief.
- **TWO reviewers per deliverable**, always both — they find near-disjoint
  defect sets. Reviewer mechanics live in `dual-review`.

## The loop

1. **Brief** the worker in writing (`templates/fix-brief.md`): scope,
   explicit STOP conditions, verification obligations, "one commit", report
   location. Briefs are contracts; STOP conditions honored are successes,
   not failures. A design read-out uses `templates/readout-brief.md`: its
   standing lens (a positive witness, the coverage-gap list closed with
   ad-hoc builds, the fixture-source check) is required before any ruling is
   issued — a ruling measured only on the committed fixtures inherits their
   gaps. The project's plan names the concrete toolchains and fixtures.
2. Worker **implements**; on STOP, triage before any fix: classify each
   surfaced failure as (a) harness/check defect, (b) truth/data defect, or
   (c) product defect — live-probe before concluding. (a)/(b) fix in the
   worktree; (c) gets root cause + repro + fix sketch and its own branch off
   the mainline, never mixed into the workload branch.
3. **Dual review + fix rounds:** invoke `dual-review` over the landed,
   immutable diff and run its loop to the converged (or escalated) verdict.
   Pass EVERY parameter explicitly — never inherit a `dual-review` default:
   - `scope=<the deliverable's commit range>`
   - `reviewers=<configured>`
   - `fix=worker:<session>` — all fixes land through the worker; each fix
     brief goes to a FRESH worker session under that name (worker rotation,
     below)
   - `verify=none` — gates are this skill's own concurrent layer (below); a
     plan may additionally map a focused battery to `verify`
   - `rounds=-1` — loop until a full-scope round is clean; ping-pong
     detection still escalates
   - `tag`/`outdir`/`instructions` per the plan's report conventions,
     exclusions, and focus areas
   You remain the triager and own the ledger and the verdict. A converged
   verdict (per `dual-review`'s behavior-scoped bar) closes the deliverable;
   the next brief starts the next one.

## Gates

- Orchestrator-owned, launched detached, never awaited in-tool. Launch via
  `scripts/launch-detached.sh <pidfile> <log> <cmd...>`, which prints the
  REAL pid, and arm `scripts/watch-gate.sh <pid> <log>` on that value — it
  detects stalls (log + worker CPU frozen), not just exit. Never derive the
  pid from `$!` (the transient `setsid` wrapper) or `pgrep -f <pattern>`
  (matches the harness's own `bash -c` wrapper, or a leftover process that
  never exits): a watcher armed on either reports a false exit or waits
  forever. Read the pid back from the pidfile every time you arm a watcher.
- Validation is a junit **set-diff** vs the previous accepted baseline
  (`scripts/junit_setdiff.py`) — identity-level, never summary totals.
- Gates run CONCURRENT with review rounds at the same commit. Any code fix
  invalidates the gate → fresh gate at the new tip. Warm re-gates at an
  identical source state are valid evidence.
- Parallelism is a MEASURED property of the current machine and load: check
  `nproc` and `uptime`, settle it with a quick 1x-vs-Nx timing probe, and
  re-measure after any machine change. Never raise it on a load-bearing gate
  first. Serial is reserved for what evidence forces serial (measured
  concurrency artifacts, source races).

## Probe policy (symmetric)

Both reviewers may run light scoped live probes (single-item, no mass builds)
even while a bounded-parallelism gate runs. Heavy execution never overlaps a
gate. The worker overlaps a running gate only with non-execution work.

## Merges

The USER merges every PR, and grants each merge explicitly. Your job ends at
a merge-READY PR: push the branch, open the PR as a draft after the first
item that touches `src/` or `test/`, update it after EVERY item so the user
can review whenever they have time, body = the merge report. Mark it ready
exactly when (a) `dual-review` returns a converged verdict (a full-scope
round — round 1 or the sweep — with zero behavior findings) AND (b) the gates at the merge tip match the expected set-diff.
When the user reviews in parallel, push review/fix commits BEFORE the
merge-tip gate runs so the inspection overlaps the gate. After the user
merges: pull the mainline, record the merged tip and accepted baselines,
then hand off; successor workloads wait for the merge. Merge reports call out
every accepted-open re-pin and golden/baseline correction the merge carries.

## Token economy

- **Output.** Findings, STOP reports and evidence go in report files; a
  worker's or reviewer's final message is a short summary of its report.
  Your own interim status is terse and only when it carries a decision or a
  blocker. Never at the cost of work quality: STOP/error reports,
  escalations and verdicts keep full evidence.
- **Commit-scoped review rounds** — semantics in `dual-review`. Never widen
  an iteration round's scope "to be safe".
- **Structural closes over arm-by-arm fixes.** Review-round count dominates
  loop cost, and per-instance patches buy extra rounds. When a round or
  sweep surfaces a SECOND instance of one defect mechanism, the next fix
  brief demands a STRUCTURAL close — route the decision class through one
  provable chokepoint with an enforced soundness argument (e.g. a required
  parameter a new call site cannot omit), plus a per-site coverage table and
  pins proving each guard load-bearing. For a workload whose core is a large
  design-surface family, the INITIAL brief demands the chokepoint. The
  soundness argument targets states the pipeline actually reaches, never
  hostile future code.
- **Orchestrator-run batched batteries.** Fix briefs require the worker to
  implement + run FOCUSED tests only. The expensive battery (full slices,
  differentials, gate runs) is yours: wrap it in `review-scripts/run-battery.sh`
  (detached, ONE completion signal), then relay the summary to the worker.
  Prefix a leg with `? ` when its nonzero exit is expected and carries the
  evidence (designed drift): the summary marks it INFO, not FAIL (an INFO
  leg returning 0 is tagged for review). `BATTERY_LEG_TIMEOUT=<secs>` bounds
  each leg. For stall detection, arm `watch-gate.sh` on
  `<summary>.d/current.log` (a symlink to the active leg's log). When a
  round interleaves judgment legs with pure runs, the worker gets ONLY the
  judgment legs; you run the pure legs between them. A worker that owns a
  long run never polls it in-turn: detach it and end the turn, or hand it
  back.
- **One wake-up per phase.** `review-scripts/watch-panes.sh` watches several panes
  and/or `--file <path>[:<pid>]` targets with one watcher; `run-battery.sh`
  gives one battery notification. Each wake-up resends the session context
  — minimize wake-ups, not just words.
- **Worker rotation per brief.** Every fix/implementation brief goes to a
  FRESH worker session started from state pointers; the previous session is
  killed at its STOP. A worker's context only grows, and each turn pays for
  all of it; a rotation is one re-read that pays back within a dozen turns.
- **Model tiering (worker).** MECHANICAL-ONLY briefs (ledger re-cuts from a
  reading, docs, hygiene batches, evidence regeneration) may run on a
  separate cheaper session — another model, or a lower effort tier set at
  that session's launch (effort is session-level) — not the configured
  implementer; the brief says so. Design read-outs, structural closes,
  regression investigations and anything with a judgment call stay on the
  configured implementer at full effort.
- **Turn discipline (worker).** Every brief carries: "one probe script per
  question; read files in one pass; never one file or one grep per turn; a
  long run = ONE detached launch + ONE waiter, and the turn ENDS while it
  runs — never re-poll in-turn, never a second waiter on one file." Worker
  turn count, not brief length, is the cost.
- **Codex sessions wait by wake-up, never by polling.** A codex agent that
  launches a long run goes through `review-scripts/codex-wake.sh` (detached), which
  runs the command and wakes the session ONCE when it ends — `codex queue`
  for an interactive (TUI) session; `--resume` (`codex exec resume`) for a
  headless thread, whose process has already exited (a message queued to a
  running `codex exec` is never consumed). The agent learns its thread id
  with `review-scripts/codex-own-thread.sh`, launches from its worktree with an
  absolute `--log`, and ENDS its turn. Your watcher on a headless codex
  session is then its report FILE alone, not `file:pid`. Every codex brief
  carries the exact command (see `templates/fix-brief.md`).
- **Orchestrator turn discipline.** Your own turns are the largest cost line.
  Write the bookkeeping (ledger row, PR body, review-ledger rows, report
  corrections) ONCE per phase (dispatch, land, verdict), in one command; one
  command per decision (brief + session + dispatch + watcher in one turn);
  read a report once, with one bounded `awk`/`sed`.
- **Workload boundaries are context resets.** Run each workload in a fresh
  orchestrator session with the plan ledger as the only carried context.
- **Fresh sessions start from state pointers, not re-reads.** A worker or
  successor brief carries a compact state digest plus POINTERS to exactly
  the sections/files the round needs — not the full campaign history, all
  prior reviews, or whole diffs. Full-context re-reads are reserved for
  briefs that genuinely require them (a convergence sweep's fresh-eyes
  mandate, a package handoff) and say so explicitly.

## Ledger discipline

The plan's ledger rows are state pointers, not histories: update at every
milestone (dispatch, land, verdicts, gate results, merge), trim closed rows to
outcome + artifact pointers, and write a SHUTDOWN HANDOFF row before any
planned stop. The ledger is the recovery record — a successor session
reconstructs solely from it plus git.

## Operational gotchas

- tmux targets: the only exact-match form valid for BOTH command classes is
  `'=NAME:'` (trailing colon). Bare `NAME` prefix-matches — a killed
  session's target silently resolves to a longer-named successor; bare
  `=NAME` satisfies session-taking commands (`has-session`) but fails on
  pane-taking ones (`capture-pane`/`send-keys`). The scripts normalize their
  session args, so pass plain names to them; use `'=NAME:'` yourself for any
  direct tmux call. Long `send-keys` payloads need a second Enter —
  `tmux-dispatch.sh` handles it.
- Verify watcher PIDs against `ps -o args=` — launcher pids are transient.
- `%CPU` in `ps` is a lifetime average; use cumulative `TIME` deltas to judge
  whether a process is actually working.
- Worker panes: `scripts/watch-pane.sh <session>` — exits on idle (done), an
  interstitial (needs input), or the session gone. Busy is the CLI's
  interrupt hint; the "N shell" status-bar count is NOT a busy signal.
  Answer safety-check interstitials with "keep waiting", never switch the
  model. Commit detection is `git log` after the idle event.
- Pacing follows `dual-review` (Pacing): passive watchers and task
  notifications only, for you AND the worker. Monitors die with the session:
  a successor re-arms them once at start.
