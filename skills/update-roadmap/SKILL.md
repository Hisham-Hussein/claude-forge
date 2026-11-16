---
name: update-roadmap
description: Updates roadmap folder (ACTIVE.md, QUEUE.md) based on conversation progress and git history. Maintains continuity across sessions by synchronizing roadmap/ with actual work done.
---

# Update Roadmap

Synchronize `roadmap/` with actual work done — conversation progress, git history, and manual completions.

## Before starting

**Read [steps.md](steps.md) now.** It contains the complete 11-step process. Do not proceed from memory — load the steps from disk every time.

## Files to update

- `roadmap/ACTIVE.md` — progress, checked items, "How to Continue"
- `roadmap/QUEUE.md` — new discoveries, completed removals, prioritization

## Checklist

Copy this and track progress:

```
Roadmap Update Progress:
- [ ] Step 0: Check git history for cross-session work
- [ ] Step 1: Analyze conversation for completions, discoveries, decisions
- [ ] Step 2: Update ACTIVE.md (check off criteria, update progress, How to Continue, delete finished history)
- [ ] Step 3: Update QUEUE.md (delete completed items, add discoveries, fresh-agent check)
- [ ] Step 4: Check artifacts index (if artifacts/ exists)
- [ ] Step 5: Ensure handoff clarity
- [ ] Step 6: Verify ACTIVE.md section alignment (re-read from disk)
- [ ] Step 7: Memory sync check
- [ ] Step 8: Run the roadmap check (scripts/check-roadmap.cjs), before committing
- [ ] Step 9: Present summary to user
- [ ] Step 10: Invoke update-dashboard if the project has it
```

## Context

Active work:
@roadmap/ACTIVE.md

Queue and backlog:
@roadmap/QUEUE.md
