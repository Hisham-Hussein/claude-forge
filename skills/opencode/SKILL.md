---
name: opencode
description: Delegate a coding task to OpenCode (OpenCode Go, DeepSeek V4 Flash/Pro and other OpenCode models) as a headless sub-agent - Claude writes the prompt, picks the model, effort and read or write access, OpenCode runs it in a sandbox, and Claude reads the final message. Use when the user says "use OpenCode", "ask OpenCode", "have OpenCode/DeepSeek fix/review/investigate this", "get a second opinion from OpenCode", "run it on OpenCode Go", or wants a cheap second implementation, review or diagnosis pass by a non-Claude model, even if they don't name the skill. For running a whole plan with OpenCode seats, use codex-sdd with "with OpenCode" instead.
---

# OpenCode as a sub-agent

One run = one OpenCode turn, headless, ending when OpenCode's turn ends. You decide the task,
model, effort and access; the runner enforces access with an OS sandbox (bubblewrap) and returns
OpenCode's final message. Runner: `$R = ${CLAUDE_SKILL_DIR}/scripts/opencode-exec.sh`.

## 1. Check, once per session

`$R check` must print `ready: ... default model <m>`. If it prints `not ready`, stop and tell the
user what it said (usually `opencode auth login` to sign in to OpenCode Go). `$R models` lists the
usable models, whether each is free or paid, and the effort variants each one offers.

Two free models are vetted and always allowed: `opencode/deepseek-v4.1-flash-free` (zero
retention, no training) and `opencode/subq-savant-1.4-free` (no training; its own daily request
limit), per OpenCode's model docs as of 2026-12-22. Other free-tier models (`*-free`, and zero-cost
OpenCode models such as `big-pickle`) are refused unless `OPENCODE_ALLOW_FREE=1`: their terms may
let OpenCode use prompts for training. Set it only for throwaway code the user is happy to share;
with it set (export it before `check`), `check` reports ready on free models even when OpenCode is
not signed in.

Client or proprietary code: zero retention for DeepSeek on OpenCode rests on provider agreements
that can change. Before the first run on such a repo in a session, confirm with the user.

## 2. Write the prompt file

OpenCode starts with no memory of this conversation and cannot use Claude skills, and the runner
keeps it from loading the user's personal `~/.claude/CLAUDE.md`. (It does read the repo's own
`CLAUDE.md`/`AGENTS.md`.) So the prompt file must hold everything the task needs:

- the goal and why, the exact files or commit range, and what "done" means;
- constraints (don't change tests, don't commit, which commands are forbidden or cost money);
- how to verify (the focused test command), and that it should run it in the foreground;
- the final message you want back, in a shape you can check: e.g. `STATUS: DONE|BLOCKED <why>`,
  the files changed, the test result; for a review, findings with `file:line`, input, expected and
  actual output.

Put the prompt in the scratchpad (not the repo) unless the task needs it there.

## 3. Pick model, effort and access

- **Model:** leave `--model` out for every run, reviews included. The runner follows a free-first
  chain: `opencode/deepseek-v4.1-flash-free` (OpenCode's limited-time promotion of the same DeepSeek
  V4.1 Flash 1214 the Go plan serves), then the paid `opencode-go/deepseek-v4.1-flash`, then
  `opencode/subq-savant-1.4-free` (about level on coding, slower). When a link is gone,
  rate-limited or out of quota it reruns the call on the next one by itself and says so; this
  spends the free promotion before the Go plan's quota. `OPENCODE_NO_FALLBACK=1` turns it off.
  Use another model (for example `opencode-go/deepseek-v4-pro`) only when the user names it. Other
  paid models stay on `opencode-go/`: they run on the flat Go plan, while paid `opencode/` models
  (OpenCode Zen) are billed per token. A paid model named without a provider means the Go one:
  "Kimi" is `opencode-go/kimi-k3.1-pro`.
- **NVIDIA's free models** (`nvidia/...`, e.g. `nvidia/moonshotai/kimi-k3.1-pro`): only when the user
  says "NVIDIA". NVIDIA's trial terms allow evaluation only and let it use prompts to improve its
  models, so the runner refuses them with `--write` and never picks one as the default. It loads the
  key itself from `~/.config/nvidia/agent.env`; never read or print that file.
- **Effort:** `none|minimal|low|medium|high|xhigh|max` (default `medium`). Each model offers its own
  variants; the runner takes the nearest one at or above what you ask and prints it. Raise effort
  for subtle bugs and reviews; lower it for mechanical edits.
- **Access:** `--read` for reviews, diagnosis and research: the whole filesystem is read-only to
  OpenCode (it gets a private temp dir). `--write` for changes: the current directory, `/tmp` and
  each `--add-dir <dir>` are writable, nothing else. Run from the repo root.

## 4. Run it

Through Bash with `run_in_background: true` (a run can outlast the Bash timeout; you are notified
when it exits):

```bash
$R --write|--read [--model <provider/model>] [--effort <e>] --prompt-file <prompt.md> \
   --last-message <result.md> [--events <events.jsonl>] [--session <id>] > <run.log> 2>&1
```

- `<result.md>` is OpenCode's final message; `<run.log>` is a readable transcript (tool calls, text)
  ending with `session=<id>` and the token counts.
- `--session <id>` continues that earlier OpenCode session (follow-ups such as "now fix finding 2")
  instead of starting fresh.
- Never run two `--write` runs on the same directory at once.
- Timeout: `OPENCODE_TIMEOUT` seconds, default 3600.

Exit codes: 0 done. 2 bad call, empty prompt, or model/variant unavailable: fix it, nothing ran.
3 timed out. 4 usage limit: the whole chain is used up (or the user's named model hit its cap):
stop and tell the user; do not quietly redo the work yourself. If the message says a model
"stopped mid-run", a `--write` run may have left edits: revert them, then rerun with the `--model`
it names. 5 empty or cut-off result (OpenCode can record a dropped stream as
a clean stop): not done, revert any partial edits and run again fresh. 6 sandbox unavailable. Any
other non-zero: read the end of `<run.log>`.

## 5. Judge the result yourself

OpenCode's message is a claim, not proof. After a `--write` run, read `git diff`, run the tests
yourself and check nothing changed outside the task (`git status`). After a `--read` run, open the
cited lines and confirm each finding before you repeat it or act on it. Tell the user which model
and effort ran (the runner's first line) and what you checked.
