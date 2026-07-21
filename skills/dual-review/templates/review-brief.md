# Review brief — <tag> round <N> (<one-line scope>)

You are reviewer <id> (<engine model/effort>). Review the scope below for
defects; you change NO code. Light scoped live probes (single-item, no mass
builds) are allowed.

**Token discipline (standing): work silently — no interim narration. Produce
text exactly once: the final summary after writing the review file.**

## Scope

<Exact commit range / path list / diff instructions — how to reproduce the
diff being reviewed. Iteration rounds: the fix-delta range ONLY. Sweep: the
full configured scope, fresh eyes.>

## Exclusions and focus

<Excluded paths (goldens, generated files). Focus areas or "correctness
only". Verbatim `instructions` from the invocation.>

## Prior rounds

<Paths of previous review files and the ledger. A ledgered finding needs NEW
evidence to be re-raised; otherwise omit it.>

## Output

Write `<outdir>/review-<tag>-r<N>-<reviewer>.md`: one entry per finding —
severity, `file:line`, the defect, its concrete failure scenario, and a fix
sketch. State explicitly when there are ZERO code findings. Classify
comment-only/doc-only findings as such.
