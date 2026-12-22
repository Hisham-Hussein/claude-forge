# Claude Forge

Custom skills, agents, and commands for enhanced Claude Code workflows.

## Installation

```bash
claude plugin install claude-forge
```

Or test locally:
```bash
claude --plugin-dir ~/.claude/plugins/marketplaces/claude-forge
```

## Contents

### Skills (20)

| Skill | Description |
|-------|-------------|
| `brainstorm-userstories-ac` | Systematic methodology for brainstorming comprehensive acceptance criteria |
| `article-extractor` | Extract clean content from web articles |
| `build-llm-app` | Guide for building LLM applications |
| `characterization-first` | Characterize code before refactoring |
| `contract-driven-integration` | Verify alignment between directives and execution scripts |
| `create-business-case` | Create business cases with BRD |
| `create-hooks` | Expert guidance for creating Claude Code hooks |
| `create-requirements` | Transform business cases into formal requirements |
| `deepeval` | Work with DeepEval testing framework |
| `design-concept` | Turns a design inspiration into a DESIGN.md and working screens, gated by design-review and an outside check |
| `design-review` | Reviews screens, mockups, code and DESIGN.md files against a concept's own DESIGN.md, the project's front-end rules if any and Material 3 |
| `execute-phase` | Execute phases from project plans |
| `expertise` | Domain expertise guidance |
| `fix-drift` | Fix contract drifts between directives and scripts |
| `fork-terminal` | Distribute tasks across multiple terminal sessions |
| `ship-learn-next` | Process learning content and ship insights |
| `writing-specs` | How a spec or UX document gets written: runs superpowers:brainstorming, then phases with checks and reviews, the Verification Checklist and Mode D |
| `writing-plans-in-batches` | How a plan gets written: runs superpowers:writing-plans, asks which engine reviews, then dependency batches with checks and reviews, then Mode D |
| `reviewing-documents` | Independent reviewer loop on any non-code document until it is ready for its next reader |
| `codex-sdd` | Runs an implementation plan with Claude orchestrating and Codex, OpenCode or Antigravity seats implementing and reviewing each task |
| `opencode` | Runs one OpenCode turn (free DeepSeek first, then OpenCode Go, then free Savant; NVIDIA's free models for reviews) as a sandboxed sub-agent |
| `antigravity` | Runs one Antigravity (agy) turn as a sandboxed sub-agent |
| `skills-discovery` | Discover and install agent skills |
| `tapestry` | Unified content extraction and action planning |
| `youtube-transcript` | Download and process YouTube transcripts |

### Agents (1)

| Agent | Description |
|-------|-------------|
| `ac-brainstormer` | Reviews and enhances acceptance criteria in USER-STORIES.md |

### Commands (9)

| Command | Description |
|---------|-------------|
| `/claude-forge:build-diagrams` | Create technical diagrams |
| `/claude-forge:build-llm-app` | Guide for building LLM apps |
| `/claude-forge:characterization-first` | Characterize before refactoring |
| `/claude-forge:check-contract` | Verify directive-script alignment |
| `/claude-forge:create-business-case` | Create business cases |
| `/claude-forge:execute-phase` | Execute project phases |
| `/claude-forge:fix-drift` | Fix directive-script drift |
| `/claude-forge:fork-terminal` | Distribute terminal tasks |
| `/claude-forge:update-roadmap` | Update project roadmap |

### Hooks (1)

| Hook | Description |
|------|-------------|
| `review-gate` | Step gates for `adversarial-spec-review` and `reviewing-documents`: blocks spawning reviewers (Claude agents or Codex jobs), editing the spec, committing it and ending the turn after spec edits until that step's gate file exists in `.review-state/<session id>/round-N/` (state is per session: skills write to `.review-state/${CLAUDE_SESSION_ID}/`, so one session's review never gates another and reviews can run side by side). No-op unless `.review-state/<this session's id>/active.json` exists; `Explore`, `Plan` and `claude-code-guide` agents are never gated. |

## Usage

Skills are automatically invoked by Claude based on context. Commands can be invoked with `/claude-forge:command-name`.

## License

MIT
