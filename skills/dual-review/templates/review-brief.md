# Review brief — <tag> round <N> (<one-line scope>)

You are reviewer <id> (<engine model/effort>). Review the scope below for
defects; you change NO code. Light scoped live probes (single-item, no mass
builds) are allowed. Findings go only in the review file; your final message
is a short summary of it.

**Scope/threat model: read the project's declared scope/threat model FIRST
(CLAUDE.md / AGENTS.md<, plan section>). A finding that demands new guards,
generality, or protocol must carry a `Reach:` line naming its in-domain
trigger — real input the declared domain produces, or an internal state the
pipeline actually reaches. Without one, or when the only actor is
out-of-domain input or a hypothetical maintainer misusing internals, it will
be ledgered `out-of-threat-model`, not fixed. The inverse is reportable:
complexity without an in-domain trigger is a finding whose fix is deletion.**

<Unsandboxed codex reviewers only — drop this paragraph for any other:> A
long run of your own (a live test file, a cold gate) is never polled: launch
it as `setsid nohup <scripts>/codex-wake.sh
--thread $(<scripts>/codex-own-thread.sh) --resume --resume-args "-m <m> -c
model_reasoning_effort=<e> --dangerously-bypass-approvals-and-sandbox" --log <absolute log path>
--message "DONE <run>" -- <command> >/dev/null 2>&1 </dev/null &` from the
repo directory, then END the turn; the wake-up message (rc, log path) starts
your next turn. `--resume-args` takes only `-m`, `-c` and the bypass flag —
`exec resume` rejects `-C` and `-s`. (TUI session: drop `--resume` and
`--resume-args`.)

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
severity, class (behavior / coverage / hygiene — doc-only counts as
hygiene), `file:line`, the defect, its concrete failure scenario, and a fix
sketch. State explicitly when there are ZERO behavior findings. Where the project's scope rule names a
corpus test, every entry carries an `Incidence:` line — the test's result in
the form the rule asks, or `n/a: not a shape finding`; a shape at zero
incidence is out of scope, do not file it.
