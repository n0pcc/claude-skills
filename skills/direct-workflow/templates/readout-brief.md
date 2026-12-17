# Read-out brief — <workload> <item>: <the mechanism to be ruled on>. NO code change, NO commit.

**Worker:** <engine:model:effort>, fresh session `<name>`, worktree `<path>` at `<tip>`. **Report →
`<evidence-root>/report-<item>-readout.md`.** Evidence under `<evidence-root>/<item>-logs/`. Multi-minute runs are
scripts you WRITE (a `ROOT` env parameter, never a hardcoded worktree) and HAND BACK; the orchestrator runs them from a
throwaway snapshot. Single-case probes yourself, one process at a time.

**Output (standing): full detail belongs ONLY in the report; your final message is a short summary of it. Turn
discipline: one probe script per question; read files in one pass; a long run = ONE detached launch + ONE waiter (pid or
done-file) and the turn ENDS while it runs — never re-poll in-turn, never a second waiter on one file. Scope: the
project's scope/threat model (CLAUDE.md / AGENTS.md; read it first).**

**Codex session (unsandboxed only — the sandbox kills the detached job): the one waiter IS the wake-up — from your worktree, launch the run as `setsid nohup
<scripts>/codex-wake.sh --thread $(<scripts>/codex-own-thread.sh) [--resume --resume-args "<-m/-c flags>
--dangerously-bypass-approvals-and-sandbox"] --log <absolute log path> --message "DONE <run>" -- <command> >/dev/null 2>&1
</dev/null &`, then END the turn; the wake-up message (rc, log path) starts your next turn. `exec resume` rejects `-C` and `-s`.**

## Read first (one pass)
<the issue, the rulings so far, the modules, the prior evidence — pointers, not re-reads>

## Standing lens — a ruling is measured before it is issued
Every ruling this read-out proposes carries three things, or it is not a ruling:
1. **A positive witness.** Name the concrete case on REAL input where the ruled shape actually occurs, with the
   low-level evidence. "The code was built for it" or a plausibility table is not a witness. If no committed fixture
   holds the shape, say so explicitly — that is a fixture gap, and the ruling waits for item 2.
2. **The coverage-gap list, closed with ad-hoc builds.** For the shape, state what the committed fixtures do and do
   not exhibit across the axes the project's plan names (<e.g. optimisation levels, oldest/newest toolchain,
   inlining, production types>). Build the missing shapes ad hoc (artifacts under the evidence root, never into the
   repo) on at least the oldest and the newest producer, and measure the proposed ruling on them. A ruling measured
   only on the committed fixtures inherits their gaps.
3. **The fixture-source check.** When the mechanism depends on how the fixture was produced, read the fixture source
   and say what it can and cannot exhibit and why, before any case is called "negative evidence".
Write the three as their own report section ("## Witness, gaps, fixture") ahead of the recommendation.

## §1 … §N — the measurements
<classify today's answers; measure the candidate rules on every witness + ad-hoc shape; misclassifications with
excerpts; cost>

## Recommendation
The minimal rule with zero misclassification on the witnesses + ad-hoc shapes; its tests; the expected ledger
transitions; the residues, each named with its shape. STOP conditions honoured are successes.

## Report
<sections>; the hand-back paths; NO commit.
