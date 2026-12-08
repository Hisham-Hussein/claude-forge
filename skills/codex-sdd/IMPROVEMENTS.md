# codex-sdd: improvement notes

Collected while running plan 2b (influencer-radar, `docs/superpowers/plans/2026-10-30-slice-2b-plan-limits.md`), 2026-10-31. Apply to SKILL.md after the run; each note says what happened and the proposed change.

## Dispatch and waiting

1. **The launcher's exit is not the job's end.** Task 1: the foreground `task --write` exited 0 with no final message while `status` still showed the job `running`; on cancel, Codex said `thread not found` (the session had died). Proposed: launch, then wait on `status <job-id> --json` + the job log's mtime (stall after ~6 min of silence), and read the outcome with `result <job-id>`, not the redirected stdout. Check first whether the companion's own status wait (`status --timeout-ms`, `DEFAULT_STATUS_WAIT_TIMEOUT_MS`, codex-companion.mjs:69/885) can replace a hand-written poller.
2. **`task --help` is sent to Codex as a prompt** (there is no help flag). The usage line is at `codex-companion.mjs:82`. Proposed: say so in the skill, and list the flags: `task [--background] [--write] [--resume-last|--resume|--fresh] [--model] [--effort] [--prompt-file]`.
3. **Repo-wide test runs hang in the Codex sandbox.** Task 1: the turbo `npm test` started inside `workspace-write` never completed. A test that spawns Node failed with `EPERM`, but passes outside the sandbox. Proposed: implementers run package-level tests + type-check only and report sandbox-only failures; the controller runs the full suite (the skill's "Verify it yourself" already requires this, so it costs nothing).
4. **Report before commit.** A session that dies after verification leaves no evidence unless the report is already written. Proposed: the implementer body's order is implement → test → write report → commit → final message.
5. **Run tests in the foreground.** Codex backgrounded test runs to `/tmp/*.log` and polled them; the hang happened during one of those runs. Proposed: say "foreground only" in the implementer body.

12. **Wait on the job you launched, by creation time.** My first waiter took "the newest job" ten seconds after launch. When the launch failed (an empty review range made `--prompt-file` empty), it returned the previous job's result as if it were the review. Proposed: record a start timestamp, accept only a job created after it, refuse an empty prompt file, and report NO JOB if none appears within 3 minutes. Draft: `launch.sh` + `wait-job.sh`.
13. **Controller commit guard:** after `git add`, `git status --short` shows `A `/`M ` lines, so "status is empty" is the wrong check. Check for no unstaged or untracked lines instead (`grep -v '^[AMDR] '`), and check that HEAD moved before building the review range.

## Prompt content

6. **Codex loads its own superpowers skills** (`~/.agents/skills/superpowers/using-superpowers`) on every turn. Proposed: the rules block says "do not invoke workflow skills (using-superpowers, brainstorming, subagent-driven-development, requesting-code-review…); never spawn subagents".
7. **Codex can't ask questions mid-run.** The SDD implementer template says "ask now". Proposed: replace with "report NEEDS_CONTEXT with the exact questions before writing code".
8. **Reusable pieces belong in the skill**, not rebuilt per run: a `project-rules.md` builder (CLAUDE.md verbatim rules + the plan's Global Constraints), `make-dispatch.sh` (header + brief path + rulings + rules + implementer body), `build-review.sh` (review-package + reviewer template filled + rules), `wait-job.sh` (status + stall watchdog + `result`). Drafts: `.superpowers/sdd/<plan>/` in the influencer-radar worktree for plan 2b (copy before the workspace is deleted).

## Process

9. **Pre-flight scan of a large plan** (plan 189 KB + spec 123 KB): a read-only Codex seat produced the table; the controller re-read every cited line and made each ruling itself. It found 6 findings, 3 of them real. Proposed: allow this, with the rule that the controller verifies every finding against the cited lines and rules on it, and logs the delegation as a ruling.
10. **Codex reviewers cite `/tmp/*.log` files the implementer wrote** as evidence. These are outside the workspace and disappear. Proposed: the implementer writes test logs under the plan workspace.

11. **The `workspace-write` sandbox blocks `git add`/`git commit` in a linked worktree** (Task 2: exit 128, git metadata read-only; the worktree's `.git` points into the main repo's `.git/worktrees/`). The controller commits every task. Proposed: make "the implementer writes the commit message and the exact `git add` paths in its report; the controller commits after verifying" the default, not the fallback.

14. **A failed job must be checked for the limit before its output is used.** Task 10: the job hit the ChatGPT usage limit 30 s in (`Codex error: You've hit your usage limit … try again at 4:00 PM`, status `failed`). `wait-job.sh` saw it finish and wrote `done` with the partial plan text as the result, so the limit only surfaced because the report file was missing. Proposed: on `failed` status (or any finish), grep the job log for the limit regex first and exit 4; treat a missing report file as not done.

15. **A dead job can stay `running` forever.** Task 11: the Codex turn was aborted ("turn_aborted … interrupted", in `~/.codex/sessions/.../rollout-*.jsonl`) 10 s after the last log line, the job's `pid` was gone, yet `status` kept `running`/`verifying`. The 6-min log watchdog only said STALLED. Proposed: the waiter also checks `kill -0 <job pid>`, and on stall reads the newest rollout file's tail for `turn_aborted`; on either, cancel the job, revert partial edits, re-dispatch fresh. A long silent gap with the pid alive is a long generation, not a stall.

## Applied 2026-10-31

Seats now run `codex exec` directly through `codex-exec.sh` (both providers); the codex-companion job model is gone, so the waiting notes are solved structurally rather than by a poller.

| Note | Where |
|---|---|
| 1 launcher exit ≠ job end | Gone: `codex exec` exits when the turn ends (`codex-exec.sh`) |
| 2 `task --help` sent as prompt | Gone with the companion; `codex-exec.sh` rejects unknown arguments (exit 2) |
| 3 repo-wide tests hang in sandbox | `templates/implementer-body.md` step 2; SKILL.md "Verify it yourself" |
| 4 report before commit | `templates/implementer-body.md` step 3 |
| 5 tests in the foreground | `templates/implementer-body.md` step 2 |
| 6 no workflow skills, no subagents | `templates/project-rules.md`; implementer body |
| 7 no mid-run questions | implementer body "Before You Begin"; project rules |
| 8 reusable builders | `build-prompt.sh` (implement, fix, review, rereview) + `templates/` |
| 9 delegated pre-flight scan | SKILL.md "Pre-flight scan of a large plan" |
| 10 logs outside the workspace | implementer body and fix header: logs under `<workspace>/logs/` |
| 11 sandbox blocks git in worktrees | SKILL.md "Commits": controller commits every task |
| 12 waiting on the wrong job | Gone (no job list); empty prompt file refused (exit 2) |
| 13 commit guard | SKILL.md "Commits" step 1-2 (staged statuses A, M, D, R, T, C count as accounted for) |
| 14 usage limit read as done | `codex-exec.sh` exit 4 on a failed run whose last 20 lines include a Codex error line (`ERROR:` or `Codex error:`) about the usage limit |
| 15 dead job stays running | Gone (no job registry); hang → `timeout` exit 3 |
