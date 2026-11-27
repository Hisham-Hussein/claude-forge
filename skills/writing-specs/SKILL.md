---
name: writing-specs
description: How a spec, design document or UX document gets written - spikes first, phases of about 80-120 lines each checked, reviewed by Opus 5.5 at high effort, fixed and committed, then the Verification Checklist, the builder check and Mode D. Use it instead of calling superpowers:brainstorming directly whenever the work ends in a written spec, design or UX document, even if the user only says "write the spec", "brainstorm this" or "design X"; it runs superpowers:brainstorming itself.
---

# Writing specs

**First, invoke `superpowers:brainstorming` with the Skill tool and follow it.** It leads the design conversation and its written-design steps; the two rules below set how the document is written and checked inside it. They were rules 18 and 24 of influencer-radar's CLAUDE.md and keep those numbers because its docs cite them.

## 24. How a spec gets written

Before writing, run spikes on what the design depends on: outside APIs, speed at the target size, real data. Findings go in `experiments/`.

Write a long spec or UX document in phases of about 80–120 lines. Each phase: a check script, then one independent review agent (Opus 5.5 at high effort; state the run count first), then judge every finding in the files and fix the real ones without asking, by correcting or deleting text first (new text brings new mistakes; add only when nothing else fixes it), then commit. Never draft the next phase before the current one is fixed. Then the Verification Checklist (18), the builder check and Mode D. Hisham approves only the finished spec.

## 18. Every spec must include a Verification Checklist

When writing any spec or design document (via brainstorming or otherwise), include a "Verification Checklist" appendix with five sections:

1. **Entity-State Matrix** — every entity × every state, no GAP entries remaining
2. **Contradiction Scan** — every requirement pair touching same entity/field checked
3. **Data Flow Trace** — every output field traced back to its source through the pipeline
4. **External Assumptions Register** — every assumption about external systems with verification status
5. **Requirement Traceability** — every requirement has at least one test signature

If filling the checklist reveals spec gaps, fix the spec before presenting it. The spec is not complete until the checklist has zero unresolved GAPs. This checklist runs BEFORE adversarial review — it catches structural defects mechanically so the adversarial reviewer can focus on creative issues (feasibility, scaling, architectural fit).
