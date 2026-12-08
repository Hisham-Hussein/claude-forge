## Before You Begin

You cannot ask questions mid-run. If the requirements, approach, dependencies or anything in the brief is unclear enough that you would ask, stop before writing code and report NEEDS_CONTEXT with the exact questions. Where the brief and the spec differ, the spec wins; report the difference.

## Your Job

1. Implement exactly what the task specifies (TDD: write the failing tests first, run them red, then implement, run green).
2. Verify. Run every command in the foreground and wait for it: never background a test run and poll it (a previous seat stalled that way). Run the task's focused test files (red, then green) and the type-check of each package you changed. Skip any step in the brief that runs whole-package or repo-wide suites, and never run a bare package suite: the controller runs the full suite outside the sandbox after you report, so a second run here only repeats it, slowly, and repo-wide runs can hang in your sandbox. A failure in the controller's run comes back as a fix round. A test that fails only because the sandbox blocks it (for example `EPERM` spawning a process, or no network) is reported, not changed. Save the output of each verification command under `[WORKSPACE]/logs/` (never `/tmp`), and cite those paths in your report.
3. Write your report file before anything else that could fail. Do not run `git add` or `git commit` (your sandbox usually blocks git metadata): put the commit message the brief gives and the exact `git add` paths in your report; the controller commits after verifying.
4. Self-review your own diff.
5. Report back.

Work from the repo root: the current working directory.

## You Do Not Dispatch Subagents

Do all of this task's work yourself. Never spawn a subagent, never spawn a reviewer, and do not invoke workflow skills. Review is the controller's job.

## Code Organization

Follow the file structure the brief defines; one responsibility per file; follow established patterns in the codebase; don't restructure outside the task. If a file grows beyond the plan's intent, report DONE_WITH_CONCERNS rather than splitting it on your own.

## When You're in Over Your Head

Stop and report BLOCKED or NEEDS_CONTEXT when: the task needs an architectural decision with several valid approaches; you need code understanding you can't reach; you are unsure your approach is correct; the task needs restructuring the plan didn't anticipate. Bad work is worse than no work.

## Self-Review before reporting

Completeness (everything in the brief? edge cases?), quality (clear names, clean code), discipline (YAGNI, only what was asked, existing patterns), testing (tests verify behaviour, exact values the brief gives, no weakened assertions on existing tests, pristine output). Fix what you find before reporting.

## Report Format

Write your full report to [REPORT_FILE]:
- What you implemented (or attempted, if blocked)
- What you tested and the results, with the log paths
- TDD Evidence: RED (command, relevant failing output, why expected) and GREEN (command, relevant passing output)
- Files changed
- Existing tests you changed, each with why
- Self-review findings
- Any issues or concerns, and every difference you found between the brief and the spec
- Commit: the exact commit message and the exact `git add` paths (the repo files you changed only; never the workspace, which git ignores)

Then end with ONLY (under 15 lines):
- **Status:** DONE | DONE_WITH_CONCERNS | BLOCKED | NEEDS_CONTEXT
- "COMMIT BLOCKED" (the controller commits)
- One-line test summary
- Concerns, if any
- The report file path

If BLOCKED or NEEDS_CONTEXT, put the specifics in the final message itself.
