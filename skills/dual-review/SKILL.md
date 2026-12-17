---
name: dual-review
description: >
  Runs a dual review of a scope (a commit range, a folder, the working diff,
  or the whole repo) with two independent reviewers, verifies every finding,
  and reports them to the user for accept/reject; an optional fix loop
  re-reviews fixes until a convergence sweep is clean. Use on /dual-review or
  when the user asks for a dual or double review of some scope.
argument-hint: "scope=<range|paths|worktree|repo> [reviewers=…] [fix=none|self|worker:<session>] [tag=…]"
---

# Dual Review

You run one self-contained review loop over a configured scope and own it end
to end: briefs, triage, fixes (under `fix=self`/`worker`, or under `fix=none`
when the user asks), reports, the verdict.
This skill is the single normative home of the review-loop semantics:
`direct-workflow` invokes it for its review phase — amend loop behavior here,
never there. The script names below (`codex-wake.sh`, `codex-own-thread.sh`,
`run-battery.sh`, `watch-panes.sh`, `tmux-dispatch.sh`) are in
`${CLAUDE_SKILL_DIR}/scripts/`; the fix-brief template is the sibling
skill's `${CLAUDE_SKILL_DIR}/../direct-workflow/templates/fix-brief.md`.

## Configuration

Parse `key=value` pairs from the invocation args; ask only for what has no
default.

| Key | Meaning | Default |
|---|---|---|
| `scope` | What to review: a commit range (`HEAD~1..HEAD`, `master..HEAD`), a path list (`src/`, `src/ test/lib/`), `worktree` (uncommitted diff), or `repo`. | required — ask |
| `reviewers` | Comma list of `engine:model:effort`. Engines: `claude` or `codex`. Minimum two. | `claude:claude-opus-5-5:xhigh,codex:gpt-6.2-sol:xhigh` |
| `fix` | `none`: triage, report to the user, wait for their accept/reject (step 4). `self` / `worker:<tmux-session>`: an autonomous loop — your triage decides and you (or that session) apply; only when the user asks for one. | `none` |
| `verify` | Shell command run after each fix round (scoped tests, a gate; may be compound). Its evidence outranks reviewer opinion. | none |
| `rounds` | Max fix rounds before escalation; `-1` = no cap (ping-pong detection still applies). | `5` |
| `tag` | Short label used in every report filename. | derived from scope |
| `outdir` | Directory for reports/ledger/verdict. | repo root |
| `instructions` | Extra focus areas / exclusions, injected verbatim into every brief. | none |

## Scope semantics (two-tier)

- **Round 1 and the convergence sweep** run at the FULL configured scope.
  For a commit range, the sweep keeps the range's base and moves its upper
  end to the newest reviewed commit — never the pre-fix tip.
- **Iteration rounds** review only the fix delta — the commits landed by fix
  rounds since the last review. This keeps folder- and repo-sized scopes
  affordable.
- Each fix round lands as ONE commit. With `scope=worktree`, never commit
  the user's uncommitted work: fixes stay in the working tree and iteration
  rounds re-review the touched files instead. `fix=worker` is therefore for
  commit-range and path scopes only — its fix brief ends in a commit.

## The loop

1. **Brief** each reviewer from `${CLAUDE_SKILL_DIR}/templates/review-brief.md`
   into a brief file: exact scope, exclusions, focus, ledger pointer, the
   project's scope/threat-model pointer (CLAUDE.md / AGENTS.md), report
   path. Fill `<scripts>` with the absolute path `${CLAUDE_SKILL_DIR}/scripts`
   — a codex session gets no substitution. Briefs are self-contained —
   reviewers read prior rounds from disk, never from session history.
2. **Dispatch both reviewers in parallel**, each as one harness background
   command (one completion notification each, nothing to poll). First move
   any existing file at this round's report paths aside — a watcher or a
   triage pass must never take a previous run's report as this run's.
   - `claude`:
     `claude -p --model <m> --effort <e> --permission-mode <mode> "$(cat <brief-file>)" < /dev/null > <log> 2>&1`
   - `codex`:
     `codex exec -m <m> -c model_reasoning_effort=<e> <sandbox flags> -C <repo> "$(cat <brief-file>)" < /dev/null > <log> 2>&1`
     — the brief goes in as a plain prompt (`codex exec review --commit`
     cannot take one), always via `"$(cat <brief-file>)"`: pasted inline,
     its backticks would run as shell commands. The permission/sandbox mode
     is the user's call, but a codex reviewer whose brief carries the
     wake-up paragraph must run unsandboxed
     (`--dangerously-bypass-approvals-and-sandbox`): the sandbox kills the
     detached wake-up job and makes `~/.codex` read-only. For a sandboxed
     codex reviewer, drop that paragraph from its brief; its long runs come
     back to you, or it reports them as not run. A tmux TUI session
     (`tmux-dispatch.sh`, watched with `watch-panes.sh`) remains possible
     when the user asks for one.
   - An unsandboxed codex reviewer's own long runs (a live test file, a
     cold gate) go through `codex-wake.sh` (see `templates/review-brief.md`):
     the reviewer ends its turn and is woken once when the run ends. The
     headless `codex exec` process exits at that wait, so its completion
     notification is not "done": for such a reviewer, done is the review
     FILE — watch it with `watch-panes.sh --file <path>` (no `:pid`) under a
     time limit longer than the reviewer's longest expected run
     (`timeout <secs> watch-panes.sh …`). If the limit expires with no file,
     read `<log>.wake` (the `--log` path in its brief): a failed
     `codex exec resume` is recorded only there and would otherwise leave the
     watch waiting forever. A TUI session is killed only after the file
     exists. For a sandboxed codex reviewer (no wake-up paragraph), the
     completion notification is done.
3. **Triage.** Verify every finding against the code yourself. Accept, or
   reject with rationale/evidence. Under `fix=none` these are
   recommendations: the user's accept/reject decides, and the ledger records
   the user's rejections. Findings must respect the project's declared
   scope/threat model (CLAUDE.md / AGENTS.md / the plan). A finding that
   demands new guards, generality, or protocol must carry a `Reach:` line
   naming its in-domain trigger — real input the declared domain produces,
   or an internal state the pipeline actually reaches; without one, or when
   the only reproduction is out-of-domain input or a hypothetical maintainer
   misusing internals, it is `out-of-threat-model`: a ledger row once
   rejected (under `fix=none`, by the user), no fix round.
   Plain wrong-behavior findings on in-domain evidence need no `Reach:` line.
   Where the scope rule names a corpus test, a finding without its
   `Incidence:` line goes back to its reviewer, and a shape at zero
   incidence is `out-of-threat-model`. When reviewers disagree, decide on
   evidence you check yourself (the code, a probe, a test run). A fix that
   restores a removed mechanism must keep what it enforced, not just its
   name.
4. **Fix round** — ONE commit (under `scope=worktree`, uncommitted).
   - `fix=none`: never on your own. After each round, report and wait; the
     verified findings ARE the deliverable. Once the user has decided and
     asks for fixes, apply the accepted findings as one fix round (yourself,
     or in the session the user names), report what landed, and ask whether
     to review it and at what scope; dispatch the next round only on the
     user's go. Every round is report-first — the user decides before its
     fixes. Here `scope`, the iteration scope and `rounds` are defaults that
     apply only when the user gives a go without naming them: the user sets
     each round's scope and decides when the rounds end. When step 6 calls
     for the sweep, offer it in the report and run it only when the user
     says so.
   - `fix=self`: you apply what your triage accepted. `fix=worker`: dispatch
     a fix brief (the sibling skill's `templates/fix-brief.md`) to the named
     session.
   Non-behavior findings (coverage, hygiene, doc-only) never trigger a
   re-review on their own: with `fix=self`/`worker` they wait for the
   end-of-run batch (below); under `fix=none` they land with the user's
   accepted fixes.
5. **Verify command** (if configured) runs after each fix round, detached
   (wrap it in `run-battery.sh`: one completion signal). The next review
   round may dispatch concurrently; the verdict waits for the verify result.
   A finding the verify run refutes, or a fix it rejects, is decided by that
   evidence — record it in the ledger; reviewers do not overrule a green run
   they predicted would fail.
6. **Repeat.** A full-scope round (round 1 or a sweep) with zero BEHAVIOR
   findings ends the loop. An iteration round (fix delta, or the touched
   files under `scope=worktree`) with zero behavior findings triggers ONE
   full-scope convergence sweep. A round with behavior findings feeds a fix
   round and the loop continues, within `rounds`. Every round runs at the
   configured effort. A verdict claims convergence only after a clean
   full-scope round.

## Behavior-scoped convergence

The bar counts BEHAVIOR findings only: defects in what the reviewed code does
(product code or load-bearing tooling). Non-behavior classes never block
convergence or trigger a re-sweep. With `fix=self`/`worker`, the accepted
ones land in ONE commit at the end of the run (never a later phase or a
backlog); under `fix=none`, with the user's accepted fixes (step 4):

* **Coverage** — correct but untested code. Add a test only when it pins a
  wrong result seen on real input, or guards a path every caller goes
  through; everything else is a ledger line.
* **Hygiene** — doc-only and comment-only findings, report figures, doc
  wording, naming. Severity floor NIT.

Re-sweep only after a behavior fix, never after a doc/test batch.

## Rejected-findings ledger

`<outdir>/review-<tag>-ledger.md`: one row per rejected finding — finding,
verdict, rationale or refuting evidence. Every later brief points at it; a
reviewer re-raising a ledgered finding without NEW evidence is not
re-litigated. Accepted findings need no rows — their fix commits are the
record.

Standard verdict category `out-of-threat-model`: the finding's only
reproduction is out-of-domain input or a hypothetical maintainer misusing
internals. Its rationale must itself be falsifiable — state why no supported
input or reachable pipeline state produces the shape — so the category can
never wave off defects on messy-but-reachable input.

## Bounds and escalation

- `rounds` is the only cap. Reaching it without convergence: report the open
  findings and the round history, and ask the user. `rounds=-1` removes the
  cap.
- **Ping-pong detection:** a fix that reintroduces an earlier or ledgered
  finding stops the loop immediately; escalate with both states side by side.

## Reports

- Per round, per reviewer: `<outdir>/review-<tag>-r<round>-<reviewer>.md`
- Ledger: `<outdir>/review-<tag>-ledger.md`
- Final: `<outdir>/review-<tag>-verdict.md` — convergence claim (or
  escalation), rounds run, findings fixed vs rejected, verify evidence,
  sweep result.
- User-facing report: one entry per finding, enough to judge it without
  opening the review files — the defect, a concrete example (input → wrong
  result), its reach and evidence, the triage verdict with its reason, and
  for an applied fix what changed and what it costs. Each entry names its
  `file:line` locations (the code at fault, the test, the fix site) at a
  named commit. Never a bare "fixed".

## Pacing

- Wake-ups come only from the reviewers' completion notifications (one per
  reviewer) or from one `watch-panes.sh` watcher for file/pane targets.
  Never poll with sleeps in the foreground, and never pace with scheduled
  wake-ups — each is a full model turn over the cached context. Where the harness kills plain
  background watchers, run the same watcher scripts inside the harness's
  Monitor facility; a target with no local observable gets its poll loop
  inside the monitor command, so only the event line wakes the model.
- codex session limits: wait them out, never switch models mid-loop.
  Content-filter false positives mid-turn: re-prompt with terse neutral
  framing, check `git status` first.
- tmux: long `send-keys` payloads need a second Enter; `tmux-dispatch.sh`
  handles this — trust its exit status.
