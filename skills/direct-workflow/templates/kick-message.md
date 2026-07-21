# Starter → orchestrator kick message (fixed template)

The starter fills ONLY the slots. No design content, priorities,
interpretation, or summaries of prior sessions.

## Fresh start

> You are the orchestrator for `<workload id from the plan's workload map>`.
> Read `<plan-file>` (its ledger and workflow sections) and the briefs/ledgers
> they reference; verify the git/worktree state against the ledger before
> acting; then continue the standing workflow from the ledger state.

## Restart (append to the fresh-start text)

> Your predecessor stopped. Last observable state: `<tmux tail lines / last
> commit hash / running gate PIDs>`. Verify state first; assume nothing beyond
> what the ledger + git show.
