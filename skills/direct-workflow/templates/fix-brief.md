# Fix brief — <workload> round <N>: <one-line scope>

**Worker:** <worker model/config>. Branch **`<branch>`** (tip `<hash>`). Findings:
<which review round, counts, review-file pointers>. **Report → append `## <section>`
to `<report-file>`.**

**Token discipline (standing): keep narration minimal — omit anything not
necessary. Full detail belongs ONLY in the final report and any STOP report.**

## Fixes

1. **<severity> — <title>** (`<file:line>`). <The defect, its failure scenario,
   and the required fix shape. State design guardrails the fix must respect;
   prefer stating the goal + constraints over enumerating steps.>

## Contingency — classification discipline (when fixes may unmask failures)

If new unclassified failures appear: classify (a) harness/check defect /
(b) truth-data defect / (c) product defect, live-probing representative cases
before concluding. (a)/(b) fix in the worktree; (c) → exact-keyed ledger
entries + root cause + repro + fix sketch, NO product changes on this branch.
STOP only if a cluster resists classification or a fix flips cells outside
scope.

## Verification

<Per-fix obligations: unit/meta-tests, affected slices, byte-identity or
determinism proofs, and which prior results must be reproduced exactly —
"expect the round-<N-1> result exactly; STOP on delta".>
ONE commit. Round-<N+1> dual review follows at your new tip.
