---
name: writing-plans-in-batches
description: How an implementation plan gets written - split at dependency boundaries (7-15 tasks), ask Hisham which engine reviews (Claude Opus 5.5, Codex gpt-6.2-sol, OpenCode deepseek-v4.1-flash, Antigravity gemini-4-neon), write in dependency batches with mechanical checks and one review per batch, then Mode D. Use it instead of calling superpowers:writing-plans directly whenever you write, split or extend an implementation plan, even if the user only says "write the plan", "plan this spec" or "next plan"; it runs superpowers:writing-plans itself.
---

# Writing plans in batches

**First, invoke `superpowers:writing-plans` with the Skill tool and follow it.** It sets the plan's format and task size; rule 29 below sets how the plan is split, batched and reviewed. It was rule 29 of influencer-radar's CLAUDE.md and keeps that number because its docs cite it. The batch review replaces `claude-forge:verifying-plan-tasks`' per-task verifier, so don't run both.

## 29. How a plan gets written

Split a spec's work into plans at dependency boundaries, 7–15 tasks each; a smaller plan merges into a neighbour. Before each plan, ask Hisham which engine reviews its batches: Claude Opus 5.5, Codex `gpt-6.2-sol`, OpenCode `deepseek-v4.1-flash` or Antigravity `gemini-4-neon`, each at high effort.

Write the plan with `superpowers:writing-plans`, in task batches that follow their dependencies. Each batch: grep every test, count and inventory it changes, script-check its cited lines, ask which wrong implementation would still pass each new test, and dry-run any schema SQL on a copy of the database; then one review by the chosen engine; then judge every finding in the files, fix the real ones and commit. Re-check only after fixing a CRITICAL. Never draft the next batch before the current one is committed; carry its review's lessons into the next. No separate final check: Mode D on Opus 5.5 at high effort always follows, whatever the plan's size.

Run each engine read-only: Claude as an Agent with `model: opus` and high effort; Codex with `codex-companion.mjs task --model gpt-6.2-sol --effort high`; OpenCode through the `opencode` skill; Antigravity through the `antigravity` skill.
