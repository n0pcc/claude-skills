# Fix brief — <workload> round <N>: <one-line scope>

**Worker:** <worker model/config>. Branch **`<branch>`** (tip `<hash>`). Findings:
<which review round, counts, review-file pointers>. **Report → append `## <section>`
to `<report-file>`.**

**Output (standing): full detail belongs ONLY in the report (or the STOP
report); your final message is a short summary of it.**
**Turn discipline (standing): one probe script per question; read files in
one pass, never one file or one grep per turn. A long run is launched
detached ONCE with ONE waiter (its pid or its done-file, never `pgrep -f`),
and the turn ENDS while it runs — the waiter's exit is the wake-up; never
re-poll a run in-turn, never a second waiter on the same file.**
**Codex session (unsandboxed only — the sandbox kills the detached job): the
one waiter IS the wake-up — from your worktree, launch
the run as `setsid nohup <scripts>/codex-wake.sh --thread
$(<scripts>/codex-own-thread.sh) [--resume --resume-args "<-m/-c flags>
--dangerously-bypass-approvals-and-sandbox"] --log <absolute log path>
--message "DONE <run>" -- <command> >/dev/null 2>&1 </dev/null &`, then END
the turn; the wake-up message (rc, log path) starts your next turn. `exec resume` rejects `-C` and `-s`.**

**Scope discipline (standing): as simple as possible, as complex as necessary
— per the project's scope/threat model (CLAUDE.md / AGENTS.md; read it first).
No speculative guards or generality beyond the brief; if a fix seems to
require out-of-threat-model machinery (defenses against input the domain
cannot produce, or against hypothetical maintainer misuse of internals), STOP
and report instead of building it.**

## Fixes

1. **<severity> — <title>** (`<file:line>`). <The defect, its failure scenario,
   its `Incidence:` line where the scope rule names a corpus test, and the
   required fix shape. State design guardrails the fix must respect;
   prefer stating the goal + constraints over enumerating steps.>

## Contingency — classification discipline (when fixes may unmask failures)

If new unclassified failures appear: classify (a) harness/check defect /
(b) truth-data defect / (c) product defect, live-probing representative cases
before concluding. (a)/(b) fix in the worktree; (c) → exact-keyed ledger
entries + root cause + repro + fix sketch, NO product changes on this branch.
STOP only if a cluster resists classification or a fix flips results outside
scope.

## Verification

<Per-fix obligations: unit/meta-tests, affected slices, byte-identity or
determinism proofs, and which prior results must be reproduced exactly —
"expect the round-<N-1> result exactly; STOP on delta".>
ONE commit. Round-<N+1> dual review follows at your new tip.

## Turn discipline (standing)

One probe script per question; read the files you need in one pass; never one
file or one grep per turn. Report findings in the report file, not in the pane.
