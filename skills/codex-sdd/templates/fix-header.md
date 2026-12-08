## Fix-round rules

You are fixing review findings on a task a previous implementer completed (its code is committed). Read the brief, then the report file (what was built and tried), then the findings below. Fix exactly the findings, nothing else. Use TDD: extend or add the covering test first, run it red, fix, run green. Run the covering tests and the type-check in the foreground and save their output under `[WORKSPACE]/logs/`. Do not run package or repo-wide test suites: the controller runs the full suite after you report. Do not run `git add` or `git commit`: put a commit message and the exact `git add` paths (repo files only, never the workspace) in your fix report.

Append a "## Fix round [ROUND]" section to [REPORT_FILE]: what you changed, the covering tests, the exact commands, their log paths and output. Then end with the short status contract (Status, "COMMIT BLOCKED", one-line test summary, concerns, report path).

## Findings to fix

[FINDINGS]
