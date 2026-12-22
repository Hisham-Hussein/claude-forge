---
name: codex-sdd
description: Use when the user asks to run an implementation plan with subagent-driven development where Claude orchestrates and Codex implements and reviews each task ("/codex-sdd <plan>", "run this plan with Codex as the subagents", "/codex-sdd <plan> with DeepSeek", "/codex-sdd <plan> with OpenCode reviewers", "/codex-sdd <plan> with Antigravity").
argument-hint: <plan file path> [with DeepSeek | with OpenCode | with Antigravity | with OpenCode reviewers]
---

# Codex SDD

Run `superpowers:subagent-driven-development` (SDD) on the plan in `$ARGUMENTS`, with you as the
controller and Codex CLI in every subagent seat (implementer, fixer, task reviewer, re-reviewer,
final reviewer). Each seat is one `codex exec` run that ends when the Codex turn ends. Requires
the `superpowers` plugin and the `codex` CLI. Skill files: `$K = ${CLAUDE_SKILL_DIR}`.

## Start

1. Invoke `superpowers:subagent-driven-development` and follow it in full: worktree, workspace,
   ledger, pre-flight scan, task loop, fix loop, final review, rulings list, finish. Only the
   dispatch mechanism changes, as below.
2. Pick the provider per seat. Default `openai` everywhere. "With DeepSeek" means `deepseek` in
   every seat; "with DeepSeek reviewers" (or implementers) means only those seats. DeepSeek runs on
   OpenCode Go. Only when Go reports its usage limit does the wrapper fall back to DeepSeek's own
   API by itself (if the seat left no edits; otherwise exit 4: revert, re-dispatch, and it falls back).
   "With OpenCode" (or "OpenCode Go") means `opencode` the same way, for any OpenCode Go model. Both
   run through the `opencode` skill's runner, in a bubblewrap sandbox with Codex's read/write rules.
   "With Antigravity" (or "agy", "Gemini", "Carbon") means `antigravity` the same way: Google's agy
   CLI on the user's AI Pro plan, through the `antigravity` skill's runner, in the same sandbox.
   Antigravity seats share one plan quota: keep to one seat at a time.
3. Check each provider you will use: `$K/codex-exec.sh check --provider <openai|deepseek|opencode|antigravity>`
   must print `ready`. If not, stop and tell the user what it printed.
4. DeepSeek or OpenCode on a repo with client or proprietary code: OpenCode Go's zero retention for
   its DeepSeek models rests on a monthly-renewed agreement, and the DeepSeek API fallback stores
   prompts in China. Confirm with the user once per plan before the first DeepSeek or OpenCode dispatch.
5. Write `<workspace>/project-rules.md` from `$K/templates/project-rules.md`: paste the repo's
   CLAUDE.md rules on cost-bearing calls, gated tests, production access, deploys and env loading
   verbatim, list the concrete commands they forbid, and paste the plan's Global Constraints.
   Remove every `CONTROLLER:` comment (the prompt builder refuses the file until you do).
6. Ledger lines: `Dispatch: codex-exec (<provider per seat>)` and
   `Models: implementer <m>/<e>, reviewer <m>/<e>`.

## Prompts: build them, don't hand-write them

From the repo root of the plan's worktree (`SPEC=<spec path>` optional, named in every prompt):

| Seat | Command (prints the prompt path) |
|---|---|
| Implementer | `$K/build-prompt.sh implement <plan> N "<title>" [<rulings file>]` |
| Fix round | `$K/build-prompt.sh fix <plan> N <round> <findings file> [<rulings file>]` |
| Task reviewer | `$K/build-prompt.sh review <plan> N <base> <head> <round> [<rulings file>]` |
| Re-reviewer | `$K/build-prompt.sh rereview <plan> N <fix base> <head> <round> <findings file> [<rulings file>]` |

Pass the task's rulings file to every seat of that task once one exists: fresh fixers and
re-reviewers do not see earlier prompts.

The builder uses SDD's own templates and scripts (task brief, review package, task-reviewer and
re-review prompts) from the newest installed superpowers, this skill's Codex implementer body and
fix header, and your `project-rules.md`. It exits non-zero if a placeholder is left unfilled.
Final reviewer: fill SDD's `../requesting-code-review/code-reviewer.md` as SDD says, then append
`project-rules.md` and the line "You are a read-only reviewer: your final message is the review."
Final fix wave: fill `$K/templates/fix-header.md` by hand (findings, `final-fix-report.md` as the
report file, the workspace path), name the brief-free scope ("the final review's findings"), then
append `project-rules.md`. Its scoped re-review is also hand-filled (the builder's `rereview`
expects a task brief and `task-N-report.md`): fill SDD's `re-review-prompt.md` with the plan file
as the brief, `final-fix-report.md` as the report, the fix range and the final findings, then
append `project-rules.md` and the read-only reviewer line. Hand-written prompt files:
`final-review-prompt.md`, `final-fix-prompt.md`, `final-rereview-prompt.md`; their results go to
`final-review.md`, `final-fix-result.md`, `final-rereview.md` (each with a `.log`).
Codex cannot use Claude skills: everything it needs must be in the prompt or a file it names.

## Dispatch: replaces the Agent tool for every seat

Run from the repo root of the plan's worktree, through Bash with `run_in_background: true` (a
Codex turn can outlast the Bash timeout; you are notified when it exits):

| Seat | Command |
|---|---|
| Implementer, fix rounds, final fix wave | `$K/codex-exec.sh --write --provider <p> --model <m> --effort <e> --prompt-file <prompt> --last-message <workspace>/task-N-dispatch-result.md > <workspace>/task-N-dispatch.log 2>&1` (fix round R: `task-N-fix-R-result.md` / `.log`; final fix wave: `final-fix-result.md` / `.log`) |
| Task reviewer, re-reviewer, final reviewer | `$K/codex-exec.sh --read --provider <p> --model <m> --effort <e> --prompt-file <prompt> --last-message <workspace>/task-N-review-R.md > <workspace>/task-N-review-R.log 2>&1` (re-reviewer: `task-N-rereview-R.md` / `.log`; final reviewer: `final-review.md` / `.log`) |

- **Result:** the `--last-message` file is the seat's final message (the review, or the
  implementer's status); the `.log` is the transcript. Never point `--last-message` at the
  prompt file: the builder writes prompts to `task-N-dispatch-1.md`, `task-N-fix-R.md`,
  `task-N-review-R-prompt.md` and `task-N-rereview-R-prompt.md`. The implementer's full report is the
  report file it wrote; a missing report file means the task is not done, whatever the exit code.
- **Exit codes:** 0 done. 2 bad arguments, empty prompt file, or (OpenCode) model or variant
  unavailable: fix the call, nothing ran. 5 (OpenCode, Antigravity) empty or cut-off result: the seat is not
  done; revert partial edits and re-dispatch fresh. 6 (OpenCode, Antigravity) sandbox unavailable: stop.
  3 timed out (`CODEX_TIMEOUT`, default 3600 s): revert partial edits and re-dispatch fresh.
  4 usage limit (for `deepseek`: Go's limit with the API fallback also out, or partial edits to revert first): stop and tell the user (the line with the reset time is in the log); never
  fall back to Claude subagents. Any other non-zero: read the log tail, then re-dispatch fresh
  or stop with the error.
- **Models:** `openai` default `gpt-6.2-sol`; `deepseek` default DeepSeek Flash
  (free first: `opencode/deepseek-v4.1-flash-free`, then paid `opencode-go/deepseek-v4.1-flash`, then `opencode/subq-savant-1.4-free`, switched by the runner; Pro, `deepseek-v4-pro`, only when the user names it); `opencode` default is the same free-first chain (the `check` line names the current link; `$K/../opencode/scripts/opencode-exec.sh models` lists the rest); `antigravity` default `gemini-4-carbon` (`$K/../antigravity/scripts/agy-exec.sh models` lists the rest). Effort default `medium`. If the user names a model or effort in any wording
  ("use 6 astra", "reviewers on v4-pro, max"), use it for all seats or only the seats they name.
  Rounds 4-5 and the final review raise effort one step (`medium` → `high`) unless the user set
  it. Effort names differ by provider; the wrapper maps them (OpenAI `max` → `xhigh`; DeepSeek,
  OpenCode and Antigravity take the model's nearest variant at or above it). Record the line the wrapper printed, not what you asked.
- **Fix rounds:** always a fresh run with the `fix` prompt. There is no resume.
- **One at a time:** never run two `--write` seats at once.

## Commits: the controller commits every task

Codex's `workspace-write` sandbox blocks git metadata in a linked worktree, so implementers never
commit: their report gives the commit message and the exact `git add` paths. After verifying (below):

1. `git add <the reported paths>`, then `git status --short | grep -v '^[AMDRTC] '` must print
   nothing; any line it prints is an unstaged or untracked change the report did not account for.
   Stop and resolve it before committing.
2. `git commit` with the reported message; confirm HEAD moved before building the review range.

Committing is not fixing: never edit code yourself.

## Pre-flight scan of a large plan

SDD's pre-flight scan may be delegated to a read-only seat when the plan and spec are too large to
read in full. You then re-read every line the seat cites and make every ruling yourself, and you
log the delegation as a ruling. The seat's table is a lead list, not a verdict.

## Verify it yourself

Codex reviewing Codex is not your verification. Before marking a task complete, run the task's
covering tests, the repo-wide suite and the type-check yourself, outside the sandbox, and confirm
they pass. Implementers run only focused tests and type-checks, never package or repo-wide suites
(on one worker these took about half of each seat's time and repeated this run; repo-wide runs can
hang in the sandbox), so this run is the only full one. A failure here goes back as a fix round.
