# Update Roadmap — Detailed Steps

## Step 0: Check git history for cross-session work

Run BEFORE analyzing the conversation. This catches work done in other sessions.

```bash
git log --oneline --since="$(date -d '7 days ago' +%Y-%m-%d)"
git log --oneline --merges -10
```

- Compare commits and merged PRs against items in ACTIVE.md and QUEUE.md
- Any completed items still listed as "not started" or "in progress" → mark done
- Any merged PRs that correspond to QUEUE.md items → move out of the queue, as in Step 3

## Step 1: Analyze the conversation

Identify:
- Tasks completed in this session
- New issues, bugs, or improvements discovered
- Progress on items in ACTIVE.md
- Decisions made: each goes into the document it governs (spec, UX file, pricing doc), dated with who decided, never into a separate log or decisions file
- Any blockers that prevent continuing scheduled work
- **User-confirmed manual completions**: Scan for messages like "I did it", "done", "I'm done with X", "I finished X". These indicate work the user completed outside the agent's tools (e.g., UI changes, manual steps). Each confirmation must be reflected as a checked-off success criterion.

## Step 2: Update ACTIVE.md

- Check off completed success criteria with `[x]`
- Update progress section with THIS session's completions
- Add any new sub-tasks discovered
- Update "How to Continue" if next steps changed
- **CONSISTENCY CHECK:** Scan supplementary content (specs, plans, designs embedded below the core sections) for staleness. If research or work completed this session produced updated designs that supersede embedded specs, update the specs to match or replace with a reference to the authoritative artifact. A fresh agent must never see conflicting instructions between "How to Continue" and the specs below.
- **SIZE CONTROL:** ACTIVE.md is a Kanban board, not a history file: at most 200 lines and 40 KB. The KB limit matters because a few very long lines can dodge a line count. Step 8 enforces both.
  - **Finished history is deleted, not copied anywhere.** It leaves ACTIVE.md so each session starts light; git keeps every earlier version of the file.
  - **What may leave ACTIVE.md:** only Progress entries older than the most recent day that has entries, Success Criteria items ticked `[x]` before this session (with their heading once none are left under it; a ticked item with an unticked item under it stays), and embedded specs that exist elsewhere (below). That whole day stays, because parallel sessions each need their last entry for handoff; if the file is still over a limit, that day's oldest entries go too, but never the entry this session wrote. Current Focus, unticked Success Criteria, Blockers and How to Continue stay.
  - **Before deleting an entry or item, read it for anything still live.** Open work goes to QUEUE.md. A decision still in force goes into the document it governs (spec, UX file, pricing doc). Then delete the entry.
  - Large specs/plans that exist elsewhere → reference by file path instead of embedding, with the embedded text deleted.
  - "How to Continue" = actionable next steps + key context a fresh agent needs.
  - Core sections only: Current Focus, Success Criteria (open items and this session's), Progress (most recent day + not started), Blockers, How to Continue. Supplementary specs are OK when they're the only copy.

## Step 3: Update QUEUE.md

- Add new discoveries under the appropriate section (Next Up, topic-specific groups, or Backlog)
- Promote items to "Next Up" if they become urgent
- **Delete completed items** — do NOT leave struck-through items in Next Up. A completed item cluttering #1 misleads fresh agents about what to work on next.
- If an item was promoted from Backlog to Next Up, replace the Backlog entry with a pointer (e.g., "Promoted to Next Up #1") or remove it, first moving into Next Up any text it lacks. Never have the same item described in both sections.
- **SIZE CONTROL:** QUEUE.md holds at most 200 lines and 60 KB (Step 8). Only finished or duplicated items may leave. Open work stays: to shorten an item, first confirm a spec holds its full detail, then point to that spec and delete the long wording.
- Keep "Next Up" to roughly 5 items
- **LABELS:** Every QUEUE item starts with one bold work-area label, e.g. `**[BACK END]**`. The project's allowed labels are listed once in a `Labels:` line near the top of QUEUE.md (create it on first use from the labels already in the file, merging near-duplicates; keep the list short, about six). Use only listed labels; add a new one only when the work truly fits none. Label new items, relabel items whose label is missing or not on the list, and use the same labels on ACTIVE.md's Current Focus items, Success Criteria headings and How to Continue steps.
- **CRITICAL:** If clearing ACTIVE.md, ensure "Next Up" has at least one item (check project directives, strategic docs, or conversation context for logical next steps)
- **FRESH-AGENT CHECK (mandatory):** After all QUEUE.md edits, re-read Next Up #1 and ask: "If a fresh agent reads this right now with zero context, will it know exactly what to work on?" If #1 is a completed item, a vague reference, or points to something that doesn't match ACTIVE.md's Current Focus — fix it before proceeding.

## Step 4: Check artifacts index

Only if `artifacts/` exists:

- Scan `artifacts/` for all `.md` files (excluding ARTIFACTS-INDEX.md itself)
- Compare against files listed in `artifacts/ARTIFACTS-INDEX.md`
- If new files found that aren't in the index:
  - List the unindexed files to the user
  - Ask: "Should I add these to ARTIFACTS-INDEX.md?"
  - If yes, add entries with appropriate category (guides vs research) and brief description
- This ensures new research and guides are discoverable

## Step 5: Ensure handoff clarity

Critical for session transitions:

- If work is in-progress, note specific files modified in this session
- Note current state: tests passing/failing, build status, any errors
- "How to Continue" first step must be immediately actionable (not "continue working on X")
- Include any context a fresh agent would need to pick up seamlessly

## Step 6: Verify ACTIVE.md core section alignment

Final consistency check:

- **Re-read ACTIVE.md from disk** after all edits — do not rely on your memory of what you wrote
- Check that core sections tell the same story:
  - **Current Focus** = what we're working on right now
  - **Status** (in Progress section) = where we are in that work
  - **Success Criteria** = includes unchecked items for the current focus
  - **How to Continue** = next steps toward completing the current focus
- **Cross-check Success Criteria vs How to Continue**: For every `[x]` checked item in Success Criteria, verify it does NOT still appear in "How to Continue" or "Not Started". Checked-off items must be removed from future action lists.
- **Cross-check Success Criteria vs Not Started**: Any item in "Not Started" that has been checked `[x]` must be removed from "Not Started".
- If any section contradicts another (e.g., "Current Focus" says X but "How to Continue" says build Y instead), fix before finishing
- Common inconsistency: updating "How to Continue" but forgetting to update "Current Focus" or "Status"

## Step 7: Memory sync check

- If any project-level facts changed (deployment status, table IDs, architecture decisions, feature completions), check if memory files need updating
- Common triggers: PRs merged, new tables/fields created, infrastructure changes, key decisions made
- Update or create memory files as needed to keep future sessions informed

## Step 8: Run the roadmap check

Run this before committing, because it compares the roadmap with the last commit; if roadmap/ was already committed outside this skill this session, add `--base <the commit before that>`. `<skill directory>` is the base directory shown when this skill loaded.

```bash
node <skill directory>/scripts/check-roadmap.cjs
```

It must pass before the update is finished.

- **`LOST` line:** an unticked `- [ ]` item left the roadmap and exists nowhere else in it. Restore it; open work is never deleted.
- **`REMOVED` lines:** every other line that left the roadmap. They don't fail the check, but read each one: finished or replaced work may go; restore any line that still holds open work or a live fact.
- **Over a limit:** delete whatever Steps 2 and 3 allow. If nothing more may go, stop and tell the user which sections take the space. The user decides what happens to open work; the limit is never passed by deleting it, or by raising the limit in the script.
- **Exit code 2:** the check did not run, which is not a pass. Run it from the project root, or pass the root as the first argument. A `SKIP` line means that file had no earlier version to compare, so tell the user unless the file is new.

After any change made here, redo Step 6. The check can't tell finished from open in a `REMOVED` line, or see an item that lost up to about 30% of its words, so Steps 2 and 3 and your reading of the `REMOVED` list are what protect those.

## Step 9: Present summary to user

Summarize in ONE line only (e.g. "Roadmap updated."). No per-file breakdown, no lists. If the check could not pass, say so and name what is blocking it.

## Step 10: Update the project's dashboard (when it has one).

If the project has `.claude/skills/update-dashboard/SKILL.md`, invoke the `update-dashboard` skill now; its tick list is its own output, separate from Step 9's one line. Otherwise skip this step.
