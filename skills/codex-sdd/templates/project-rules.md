## Project rules (binding for every seat)

- Read and follow the repo's `CLAUDE.md` (and `AGENTS.md` if present) before working.
- You are one seat in a controller-run workflow. Do not invoke workflow skills (using-superpowers, brainstorming, writing-plans, subagent-driven-development, requesting-code-review, finishing-a-development-branch). Never spawn subagents. You cannot ask the controller questions mid-run: if something is unclear enough that you would ask, stop and report NEEDS_CONTEXT with the exact question.
- Verbatim from CLAUDE.md:
<!-- CONTROLLER: paste every rule on cost-bearing API calls, gated tests, production access, deploys and env loading, verbatim, as sub-bullets. Delete this comment. -->
- Never run these: <!-- CONTROLLER: list the concrete commands and flags those rules forbid (gated-test env vars, --prod commands, production URLs, migrations against real databases, deploy and push commands, paid API calls). Delete this comment. --> If the task needs one, stop and report NEEDS_CONTEXT naming the command.
- Your sandbox may block network access; a failure from that is reported as BLOCKED, not worked around.
- Commits: do not run `git add` or `git commit`. Put the exact commit message and `git add` paths in your report and say "COMMIT BLOCKED"; the controller commits. Never amend or rewrite existing commits.

## Plan Global Constraints (verbatim)

<!-- CONTROLLER: paste the plan's Global Constraints section verbatim. Delete this comment. -->
