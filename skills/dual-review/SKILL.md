---
name: dual-review
description: >
  Standalone dual-review → verify → fix loop over a configurable review scope
  (a commit range, a folder, the working diff), with per-reviewer
  engine/model/effort configuration, an optional verify-command evidence hook,
  a rejected-findings ledger, and bounded rounds. Trigger on /dual-review or
  when the user asks for a dual/double review of some scope, with or without a
  fix loop.
---

# Dual Review

You run one self-contained dual-review/fix loop over a configured scope and
own it end to end: briefs, triage, fixes (by default), reports, the
convergence verdict. This is the standalone extraction of direct-workflow's
review phase — no implementation worker required, no gates, no merges, no
plan ledger. The loop ends at a converged (or escalated) verdict; what that
authorizes is the caller's business.

This skill is the SINGLE normative home of the review-loop semantics:
`direct-workflow` invokes it for its review phase instead of carrying a copy —
amend loop behavior here, never there. Shared operational scripts and the
fix-brief template are referenced from the sibling skill
(`../direct-workflow/scripts/`, `../direct-workflow/templates/` — same repo,
installed together).

## Configuration

Parse `key=value` pairs from the invocation args; ask only for what has no
default. Everything is per-invocation.

| Key | Meaning | Default |
|---|---|---|
| `scope` | What to review: a commit range (`HEAD~1..HEAD`, `master..HEAD`), a path list (`src/`, `src/ test/lib/`), `worktree` (uncommitted diff), or `repo`. | required — ask |
| `reviewers` | Comma list of `engine:model:effort`. Engines: `claude` (detached headless one-shot) or `codex` (tmux CLI session). Minimum two; more allowed. | `claude:opus:xhigh,codex:default:xhigh` |
| `fix` | Who applies accepted findings: `self` (this session), `worker:<tmux-session>` (dispatch fix briefs there), or `none` (report-only). | `self` |
| `verify` | Optional shell command run after each fix round (scoped tests, a gate; may be a compound line — `x && y`, `x & y wait`). Its evidence outranks reviewer opinion. | none |
| `rounds` | Max iteration rounds before escalation; `-1` = unbounded (loop until converged or escalated by ping-pong detection). | `5` |
| `tag` | Short label used in every report filename. | derived from scope |
| `outdir` | Directory for reports/ledger/verdict. | repo root |
| `instructions` | Extra focus areas / exclusions injected verbatim into every review brief (e.g. "correctness only", "exclude goldens and generated files"). | none |

## Scope semantics (two-tier)

- **Round 1 and the convergence sweep** run at the FULL configured scope.
- **Iteration rounds** review only the fix delta — the commit range landed by
  fix rounds since the last review. This is what keeps folder- and repo-sized
  scopes affordable.
- With `fix=self`/`worker`, each fix round lands as ONE commit so iteration
  rounds stay commit-scoped. With `scope=worktree`, never commit the user's
  uncommitted work — iteration rounds re-review the touched files instead.

## The loop

1. **Brief** each reviewer from `templates/review-brief.md`: exact scope,
   exclusions, focus, ledger pointer, report path, silence directive. Briefs
   are self-contained — reviewers read prior rounds from disk, never from
   session history.
2. **Dispatch both reviewers in parallel.** `claude` engine: detached headless
   one-shot —
   `claude -p --model <m> --effort <e> --permission-mode <mode> \
      --append-system-prompt "You are a silent reviewer. Emit no assistant \
      text between tool calls - no preamble, no progress notes. Generate \
      text exactly once: the final summary after writing the review file." \
      "<brief>"`
   — one completion notification, no narration. `codex` engine: its own tmux
   session, dispatched via `tmux-dispatch.sh`, commit/custom-instructions
   review mode for commit-scoped rounds. Watch all tmux reviewers with ONE
   `watch-panes.sh` watcher; never poll in the foreground.
3. **Triage.** Verify every finding against the code yourself before any fix
   is dispatched or applied. Accept, or reject with rationale/evidence into
   the ledger. Reviewer disagreements resolve by the letter-vs-purpose rule:
   restorations must preserve the previous system's forcing-function
   strength, not just its record.
4. **Fix round** per `fix` mode, ONE commit. `fix=worker`: dispatch a fix
   brief (`../direct-workflow/templates/fix-brief.md`) to the named tmux
   session. Comment-only/doc-only findings: apply directly, no re-review
   round. `fix=none`: skip to the verdict after round 1 — verified findings
   ARE the deliverable; no convergence claim.
5. **Verify command** (if configured) runs after each fix round — DETACHED
   (wrap in `../direct-workflow/scripts/run-battery.sh`: one completion
   signal, never awaited in the foreground; the next review round may
   dispatch concurrently, but the verdict waits for the verify result). A
   finding the verify run refutes, or a fix it rejects, is decided by that
   evidence — record it in the ledger and move on; reviewers do not overrule
   a green run they predicted would fail.
6. **Repeat.** When a commit-scoped round returns zero code findings, run ONE
   full-scope convergence sweep; only a zero-finding sweep ends the loop —
   sweep findings feed a fix round and the loop continues. No round is
   "final" ex ante; every round runs at the configured effort.

## Rejected-findings ledger

`<outdir>/review-<tag>-ledger.md`: one row per rejected finding — finding,
verdict, rationale or refuting evidence. Every subsequent brief points at it;
a reviewer re-raising a ledgered finding without NEW evidence is not
re-litigated. Accepted findings don't need rows — their fix commits are the
record.

## Bounds and escalation

- Stop at `rounds` iteration rounds without convergence: report the open
  findings, the round history, and ask the user. `rounds=-1` removes this cap
  (caller explicitly wants the loop to run to convergence); ping-pong
  detection below still applies.
- **Ping-pong detection:** a fix that reintroduces an earlier or ledgered
  finding stops the loop immediately; escalate with both states side by side
  instead of oscillating.

## Reports

- Per round, per reviewer: `<outdir>/review-<tag>-r<round>-<reviewer>.md`
- Ledger: `<outdir>/review-<tag>-ledger.md`
- Final: `<outdir>/review-<tag>-verdict.md` — convergence claim (or
  escalation), rounds run, findings fixed vs rejected, verify-command
  evidence, sweep result.

## Token discipline

Reviewers work SILENTLY — the system-prompt directive above for headless
runs, the same directive inside every tmux brief. Orchestrating narration
terse; one wake-up per round (combined watcher + headless completion
signals). Never at the cost of work quality: triage decisions, escalations,
and the verdict keep full evidence.

## Operational gotchas

- tmux paste: long `send-keys` payloads need a second Enter ~2s later;
  `tmux-dispatch.sh` handles this — verify submission via its exit status.
- codex session limits: wait them out, never model-switch mid-loop.
  Content-filter false positives mid-turn: re-prompt with terse neutral
  framing, check `git status` first.
- Background watchers + task notifications are the pacing mechanism; never
  poll with sleeps in the foreground.
