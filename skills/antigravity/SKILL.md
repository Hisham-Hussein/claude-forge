---
name: antigravity
description: "Delegate a coding task to Google's Antigravity CLI (agy: Gemini 4 Carbon, Neon, Argon, Hydrogen, Gemini 3.8 Flash, and Opus/Sonnet 5.5 on the user's Google AI Pro plan) as a headless sub-agent - Claude writes the prompt, picks the model, effort and read or write access, agy runs it in a sandbox, and Claude reads the final message. Use when the user says \"use Antigravity\", \"ask agy\", \"have Gemini/Carbon fix/review/investigate this\", \"get a second opinion from Gemini\", or wants a second implementation, review or diagnosis pass by a Gemini model, even if they don't name the skill. For running a whole plan with Antigravity seats, use codex-sdd with \"with Antigravity\" instead."
---

# Antigravity as a sub-agent

One run = one agy turn, headless (`agy -p`), ending when agy's turn ends. You decide the task,
model, effort and access; the runner enforces access with an OS sandbox (bubblewrap) and returns
agy's final message. Runner: `$R = ${CLAUDE_SKILL_DIR}/scripts/agy-exec.sh` (write the full
path in each Bash call: shell variables don't carry over).

## 1. Check, once per session

`$R check` must print `ready: ... default model <m>`. If it prints `not ready`, stop and tell the
user what it said (usually: run `agy` once interactively to sign in). `$R models` lists the usable
models and the effort variants each one offers.

Runs draw on the plan's 5-hour and weekly quotas, shared with the user's own Antigravity use.

## 2. Write the prompt file

agy starts with no memory of this conversation and cannot use Claude skills. It reads the repo's
`AGENTS.md` and `GEMINI.md` but not `CLAUDE.md`, and sees the names of skills in `~/.agents/skills`
and `~/.gemini/skills` (not their text). So the prompt file must hold everything the task needs,
including any repo rules from `CLAUDE.md` that apply:

- the goal and why, the exact files or commit range, and what "done" means;
- constraints (don't change tests, don't commit, which commands are forbidden or cost money);
- how to verify (the focused test command), and that it should run it in the foreground;
- the final message you want back, in a shape you can check: e.g. `STATUS: DONE|BLOCKED <why>`,
  the files changed, the test result; for a review, findings with `file:line`, input, expected and
  actual output.

Put the prompt in the scratchpad (not the repo) unless the task needs it there. agy takes its
prompt only as an argument, so a prompt over 100 KB is passed as "read this file and follow it";
that works, but keep prompts lean.

## 3. Pick model, effort and access

- **Model:** default `gemini-4-carbon` (Google's strongest on the plan). Use another base name from
  `$R models` (`gemini-4-neon`, `gemini-4-argon`, `gemini-3.8-flash` for quick mechanical work,
  `claude-opus-5-5`, ...) only when the user names it, or a full id such as `gemini-4-neon-xhigh`.
- **Effort:** `none|minimal|low|medium|high|xhigh|max` (default `medium`). agy puts effort in the
  model id; the runner takes the nearest variant at or above what you ask (Carbon tops out at
  `high`) and prints it. Raise effort for subtle bugs and reviews; lower it for mechanical edits.
- **Access:** `--read` for reviews, diagnosis and research: the whole filesystem is read-only to
  agy except its own state (`~/.gemini`, `~/.config/antigravity`) and a private temp dir. `--write`
  for changes: the current directory, `/tmp` and each `--add-dir <dir>` are writable too. Run from
  the repo root. Inside the sandbox agy approves its own tool calls (`--dangerously-skip-permissions`).

## 4. Run it

Through Bash with `run_in_background: true` (a run can outlast the Bash timeout; you are notified
when it exits):

```bash
$R --write|--read [--model <base or full id>] [--effort <e>] --prompt-file <prompt.md> \
   --last-message <result.md> [--events <events.jsonl>] [--session <id>] > <run.log> 2>&1
```

- The runner, outside the sandbox, writes `<result.md>` (agy's final message) and `--events`; `<run.log>` is a readable transcript (tool calls, text)
  ending with `session=<id>`, the status and the token counts.
- `--session <id>` continues that earlier agy conversation (follow-ups such as "now fix finding 2")
  instead of starting fresh.
- Never run two `--write` runs on the same directory at once, and avoid many runs in parallel:
  they share one quota and can hit `RESOURCE_EXHAUSTED`.
- Timeout: `AGY_TIMEOUT` seconds, default 3600.

Exit codes: 0 done. 2 bad call, empty prompt, or model unavailable: fix it, nothing ran.
3 timed out. 4 usage limit (the plan's 5-hour or weekly quota): stop and tell the user; do not
quietly redo the work yourself. 5 empty or failed result: not done, revert any partial edits and
run again fresh. 6 sandbox unavailable. Any other non-zero: read the end of `<run.log>`.

## 5. Judge the result yourself

agy's message is a claim, not proof. After a `--write` run, read `git diff`, run the tests yourself
and check nothing changed outside the task (`git status`). After a `--read` run, open the cited
lines and confirm each finding before you repeat it or act on it. Tell the user which model and
effort ran (the runner's first line) and what you checked.
