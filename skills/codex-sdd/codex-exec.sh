#!/usr/bin/env bash
# codex-sdd seat runner: runs `codex exec` directly and returns when the Codex turn ends.
# Usage: codex-exec.sh check [--provider openai|deepseek|opencode|antigravity]
#        codex-exec.sh (--write|--read) [--provider openai|deepseek|opencode|antigravity] [--model <m>] [--effort <e>]
#                      --prompt-file <f> [--last-message <f>]
# --write: workspace-write sandbox (implementer, fixer). --read: read-only sandbox (reviewers).
# --provider deepseek runs DeepSeek on OpenCode (default the free opencode/deepseek-v4.1-flash-free, then paid Go, then Savant; deepseek-v4-pro
# -> opencode-go/deepseek-v4-pro). Only when OpenCode Go reports its usage limit does it fall back to
# DeepSeek's own API (codex exec with the ~/.codex-deepseek profile, deepseek-flash or deepseek-v4-pro),
# and only if the run left the working tree unchanged; otherwise it exits 4 (revert, then re-dispatch).
# --provider opencode hands the run to the opencode skill's runner (same flags; bubblewrap sandbox;
# extra exits 5 = empty or cut-off result, 6 = sandbox unavailable).
# --provider antigravity hands the run to the antigravity skill's runner (agy headless; same flags and
# exits as opencode; default model gemini-4-carbon).
# Runs in the current directory. Prints the Codex transcript; --last-message also saves the final message.
# Exit: 0 done, 2 bad arguments or empty prompt, 3 timed out (CODEX_TIMEOUT s, default 3600),
#       4 usage limit hit, other non-zero = Codex failed (read the transcript).
set -uo pipefail

# Codex's own error line, not any text that mentions limits (reviewed code may).
LIMIT_RE='^(ERROR|Codex error|error): .*(usage limit|hit your (usage )?limit|quota exceeded|insufficient_quota|insufficient balance)'
provider=openai
# The sibling skills' runners, found from this script's own place so the plugin works wherever it is installed.
HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
OPENCODE_EXEC=${OPENCODE_EXEC:-$HERE/../opencode/scripts/opencode-exec.sh}
AGY_EXEC=${AGY_EXEC:-$HERE/../antigravity/scripts/agy-exec.sh}

setup_provider() {
  case $provider in
    openai) ;;
    deepseek-api)
      KEY_FILE=${DEEPSEEK_ENV_FILE:-$HOME/.config/deepseek/.env}
      export CODEX_HOME=${DEEPSEEK_CODEX_HOME:-$HOME/.codex-deepseek} ;;
    deepseek|opencode) [ -x "$OPENCODE_EXEC" ] || { echo "opencode runner not found: $OPENCODE_EXEC" >&2; exit 2; } ;;
    antigravity) [ -x "$AGY_EXEC" ] || { echo "antigravity runner not found: $AGY_EXEC" >&2; exit 2; } ;;
    *) echo "unknown provider: $provider (openai|deepseek|opencode|antigravity)" >&2; exit 2 ;;
  esac
}

check() {
  command -v codex >/dev/null || { echo "codex CLI not found"; return 1; }
  case $provider in
    openai) codex login status 2>&1 | grep -q 'Logged in' || { echo "codex is not logged in: run 'codex login'"; return 1; } ;;
    deepseek-api)
      [ -r "$KEY_FILE" ] && grep -q '^DEEPSEEK_API_KEY=.' "$KEY_FILE" || { echo "missing DEEPSEEK_API_KEY in $KEY_FILE"; return 1; }
      [ -r "$CODEX_HOME/config.toml" ] && [ -r "$CODEX_HOME/models.json" ] || { echo "missing $CODEX_HOME/config.toml or models.json"; return 1; } ;;
  esac
  echo "ready: provider $provider, codex $(codex --version | awk '{print $2}')${CODEX_HOME:+, profile $CODEX_HOME}"
}

value() { [ -n "${2:-}" ] && [ "${2#--}" = "$2" ] || { echo "$1 needs a value" >&2; exit 2; }; }

if [ "${1:-}" = check ]; then
  shift
  case "$*" in
    "") ;;
    --provider\ *) value --provider "${2:-}"; provider=$2; [ $# -eq 2 ] || { echo "unknown argument: $3" >&2; exit 2; } ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
  setup_provider
  [ "$provider" = opencode ] && exec "$OPENCODE_EXEC" check
  [ "$provider" = antigravity ] && exec "$AGY_EXEC" check
  if [ "$provider" = deepseek ]; then
    "$OPENCODE_EXEC" check || exit 1
    provider=deepseek-api; setup_provider
    fb=$(check) && echo "fallback $fb" || echo "fallback not ready (OpenCode Go still works): $fb"
    exit 0
  fi
  check; exit $?
fi

sandbox="" model="" effort=medium prompt="" last=""
while [ $# -gt 0 ]; do
  case $1 in
    --write) sandbox=workspace-write ;;
    --read) sandbox=read-only ;;
    --provider|--model|--effort|--prompt-file|--last-message)
      value "$1" "${2:-}"
      case $1 in
        --provider) provider=$2 ;; --model) model=$2 ;; --effort) effort=$2 ;;
        --prompt-file) prompt=$2 ;; --last-message) last=$2 ;;
      esac
      shift ;;
    *) echo "unknown argument: $1" >&2; exit 2 ;;
  esac
  shift
done
setup_provider
oc_run() {
  [ -n "$sandbox" ] || { echo "need --write or --read" >&2; exit 2; }
  [ "$sandbox" = read-only ] && oc_mode=--read || oc_mode=--write
  "$OPENCODE_EXEC" "$oc_mode" ${1:+--model "$1"} --effort "$effort" --prompt-file "$prompt" ${last:+--last-message "$last"}
}
tree_state() { { git status --porcelain=v1 -uall; git diff; } 2>/dev/null | md5sum; }
if [ "$provider" = opencode ]; then oc_run "$model"; exit $?; fi
if [ "$provider" = antigravity ]; then
  [ -n "$sandbox" ] || { echo "need --write or --read" >&2; exit 2; }
  [ "$sandbox" = read-only ] && agy_mode=--read || agy_mode=--write
  "$AGY_EXEC" "$agy_mode" ${model:+--model "$model"} --effort "$effort" --prompt-file "$prompt" ${last:+--last-message "$last"}
  exit $?
fi
if [ "$provider" = deepseek ]; then
  case ${model:-deepseek-flash} in
    deepseek-pro|deepseek-v4-pro|*/deepseek-v4-pro) oc_model=opencode-go/deepseek-v4-pro api_model=deepseek-v4-pro ;;
    *) oc_model=opencode/deepseek-v4.1-flash-free api_model=deepseek-flash ;; # free first; opencode-exec falls back to paid Go, then Savant
  esac
  before=$(tree_state)
  oc_run "$oc_model"; status=$?
  [ "$status" -eq 4 ] || exit "$status"
  if [ "$(tree_state)" != "$before" ]; then
    echo "codex-exec: OpenCode Go usage limit hit after the seat changed files: revert its edits, then re-dispatch (it will fall back to the DeepSeek API)"; exit 4
  fi
  echo "codex-exec: OpenCode Go usage limit hit: falling back to the DeepSeek API"
  provider=deepseek-api model=$api_model; setup_provider
  check >/dev/null || { echo "codex-exec: DeepSeek API fallback not ready: $(check)"; exit 4; }
fi
[ -n "$sandbox" ] || { echo "need --write or --read" >&2; exit 2; }
[ -s "$prompt" ] || { echo "prompt file missing or empty: ${prompt:-<none>}" >&2; exit 2; }

# Effort names differ: OpenAI takes none|minimal|low|medium|high|xhigh; DeepSeek low|medium|high|max.
case $provider:$effort in
  openai:none|openai:minimal|openai:low|openai:medium|openai:high|openai:xhigh) ;;
  openai:max) effort=xhigh ;;
  deepseek-api:none|deepseek-api:minimal) effort=low ;;
  deepseek-api:xhigh|deepseek-api:ultra) effort=max ;;
  deepseek-api:low|deepseek-api:medium|deepseek-api:high|deepseek-api:max) ;;
  *) echo "unsupported effort for $provider: $effort" >&2; exit 2 ;;
esac
# Pin the backend: an inherited config.toml must not reroute an "openai" seat elsewhere.
case $provider in
  openai) model=${model:-gpt-6.2-sol}; pin=(-c model_provider=openai) ;;
  deepseek-api) pin=(-c model_provider=deepseek); set -a; . "$KEY_FILE"; set +a ;;
esac

# CODEX_NETWORK=1: network and loopback inside workspace-write (npm installs, local test servers), as the OpenCode and Antigravity seats have.
[ "${CODEX_NETWORK:-}" = 1 ] && [ "$sandbox" = workspace-write ] && pin+=(-c sandbox_workspace_write.network_access=true)
echo "codex-exec: provider=$provider model=$model effort=$effort sandbox=$sandbox network=${CODEX_NETWORK:-0}"
log=$(mktemp)
trap 'rm -f "$log"' EXIT
# approval_policy=never: exec can't answer approval requests (0.177+ defaults to on-request and refuses them), so the seat must not ask.
timeout -k 30 "${CODEX_TIMEOUT:-3600}" codex exec --skip-git-repo-check --sandbox "$sandbox" -c approval_policy='"never"' "${pin[@]}" -m "$model" \
  -c model_reasoning_effort="$effort" ${last:+-o "$last"} - < "$prompt" 2>&1 | tee "$log"
status=${PIPESTATUS[0]}

[ "$status" -eq 0 ] && exit 0
if [ "$status" -eq 124 ] || [ "$status" -eq 137 ]; then
  echo "codex-exec: TIMED OUT after ${CODEX_TIMEOUT:-3600}s"; exit 3
fi
# Only a failed run's closing lines count: reviewed code may itself mention usage limits.
if tail -n 20 "$log" | grep -qiE "$LIMIT_RE"; then
  echo "codex-exec: USAGE LIMIT: $(tail -n 20 "$log" | grep -iE "$LIMIT_RE" | tail -1)"; exit 4
fi
exit "$status"
