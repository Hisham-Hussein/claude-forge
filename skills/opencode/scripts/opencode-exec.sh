#!/usr/bin/env bash
# opencode-exec.sh: run one OpenCode turn headless, inside an OS sandbox, and return when it ends.
# Usage: opencode-exec.sh check                 # ready / not ready, and the default model
#        opencode-exec.sh models                # usable models and their effort variants
#        opencode-exec.sh (--write|--read) [--model <provider/model>] [--effort <e>] [--add-dir <d>]...
#                         [--session <id>] [--agent <name>] [--provider opencode]
#                         --prompt-file <f> [--last-message <f>] [--events <f>]
# Runs in the current directory (the workspace). --read: the whole filesystem is read-only to the
# agent (it gets a private TMPDIR). --write: the workspace, /tmp and each --add-dir are writable.
# Prints a readable transcript; --last-message saves the final message, --events the raw JSON events.
# Exit: 0 done, 2 bad arguments / empty prompt / model or variant unavailable (nothing ran),
#       3 timed out (OPENCODE_TIMEOUT s, default 3600), 4 usage limit, 5 empty or cut-off result,
#       6 sandbox unavailable, other non-zero = OpenCode failed (read the transcript).
# Env: OPENCODE_SEAT_MODEL (default model), OPENCODE_ALLOW_FREE=1 (allow unvetted *-free models: their
#      terms may let OpenCode train on prompts; throwaway code only), OPENCODE_NO_FALLBACK=1 (no switch
#      from the free DeepSeek to the paid one), OPENCODE_SANDBOX=off (no sandbox).
# Fallback chain: free DeepSeek V4.1 Flash 1214 (OpenCode's promotion, the default while listed) -> the
# paid Go DeepSeek V4.1 Flash (same model) -> free SubQ Savant 1.4. When a link is gone, rate-limited
# or out of quota, the run moves to the next one by itself.
# nvidia/ models (NVIDIA's free trial endpoint) run with --read only and are never the default; their
# key is read from NVIDIA_ENV_FILE (default ~/.config/nvidia/agent.env) when NVIDIA_API_KEY is unset.
set -uo pipefail

LIMIT_RE='usage limit|rate.?limit|quota|insufficient|exceeded|too many requests|429|limit reached'
EFFORTS=(none minimal low medium high xhigh max)
# Seats must not inherit Claude's personal rules or skills; the prompt carries what the seat needs.
export OPENCODE_DISABLE_CLAUDE_CODE_PROMPT=1 OPENCODE_DISABLE_CLAUDE_CODE_SKILLS=1 OPENCODE_DISABLE_AUTOUPDATE=1

# Free models whose provider, per OpenCode's model docs (checked 2026-12-22), keeps no data or does not
# train on it: allowed without OPENCODE_ALLOW_FREE. Recheck the docs before adding one.
FREE_FIRST=opencode/deepseek-v4.1-flash-free LAST_RESORT=opencode/subq-savant-1.4-free
VETTED_FREE=" $FREE_FIRST opencode/subq-savant-1.4-free opencode-go/subq-savant-1.4-free "
orig_args=("$@")

die() { echo "opencode-exec: $2" >&2; exit "$1"; }
value() { [ -n "${2:-}" ] && [ "${2#--}" = "$2" ] || die 2 "$1 needs a value"; }
# Free tier: a *-free model, or a zero-cost model on OpenCode's own provider (e.g. big-pickle).
is_free() { case $VETTED_FREE in *" ${1%%#*} "*) return 1 ;; esac; case $1 in *-free|*-free\#*) return 0 ;; esac; model_list | awk -F'\t' -v m="${1%%#*}" '$1 == m && $3 == "free" {f=1} END {exit !f}'; }

# Usable models as "provider/id<TAB>variant,variant<TAB>free|paid" (OpenCode's catalog, via its local service).
model_list() {
  opencode api model.list 2>/dev/null | jq -r '.data[]? | select(.enabled != false and ((.status // "active") | . == "active" or . == "beta"))
    | "\(.providerID)/\(.id)\t\([.variants[]? | if type == "string" then . else (.id // .name) end] | join(","))\t\(
      if (.id | endswith("-free")) or (.providerID == "opencode" and ([.cost[]? | .input, .output] | all(. == 0))) then "free" else "paid" end)"'
}

# The paid DeepSeek Flash: the Go plan (opencode-go/, flat monthly) over OpenCode Zen (opencode/, billed
# per token), and the plain model over its -fast/-ultra-fast versions (they cost more).
paid_model() {
  model_list | awk -F'\t' 'tolower($1) ~ /deepseek.*flash/ && $3 == "paid" && $1 !~ /^nvidia\// {
    r = ($1 ~ /^opencode-go\//) ? 0 : 2; if ($1 ~ /fast/) r++
    if (best == "" || r < br) { best = $1; br = r } }
    END { print best }'
}
listed() { model_list | cut -f1 | grep -qxF "$1"; }
default_model() {
  [ -n "${OPENCODE_SEAT_MODEL:-}" ] && { echo "$OPENCODE_SEAT_MODEL"; return; }
  if listed "$FREE_FIRST"; then echo "$FREE_FIRST"; return; fi
  local m; m=$(paid_model)
  [ -z "$m" ] && listed "$LAST_RESORT" && m=$LAST_RESORT
  [ -z "$m" ] && [ "${OPENCODE_ALLOW_FREE:-}" = 1 ] && m=$(model_list | cut -f1 | grep -iE 'deepseek.*flash' | head -1)
  echo "$m"
}
# A link of the chain failed (gone, rate limit, quota): rerun the same call on the next link, unless the
# failed run may have left edits behind (a --write run that used a tool), which the caller reverts first.
fall_back() {
  [ "${OPENCODE_NO_FALLBACK:-}" != 1 ] || return 0
  local cur=${model%%#*} paid next=""; paid=$(paid_model)
  if [ "$cur" = "$FREE_FIRST" ]; then next=$paid; [ -n "$next" ] || listed "$LAST_RESORT" && next=${next:-$LAST_RESORT}
  elif [ -n "$paid" ] && [ "$cur" = "$paid" ] && listed "$LAST_RESORT"; then next=$LAST_RESORT
  fi
  [ -n "$next" ] || return 0
  if [ "$mode" = write ] && [ -s "${ev:-/dev/null}" ] && grep -q '"type":"tool_use"' "$ev"; then
    echo "opencode-exec: $cur stopped mid-run (limit or outage): revert its edits, then rerun with --model $next"; exit 4
  fi
  echo "opencode-exec: $cur unavailable or limited ($1): rerunning on $next"
  exec "$0" "${orig_args[@]}" --model "$next"
}

sandbox_ok() { [ "${OPENCODE_SANDBOX:-on}" = off ] || bwrap --ro-bind / / --dev /dev --proc /proc true 2>/dev/null; }

check() {
  command -v opencode >/dev/null || { echo "not ready: opencode CLI not found"; return 1; }
  command -v jq >/dev/null || { echo "not ready: jq not found"; return 1; }
  command -v bwrap >/dev/null || [ "${OPENCODE_SANDBOX:-on}" = off ] || { echo "not ready: bwrap (bubblewrap) not found"; return 1; }
  sandbox_ok || { echo "not ready: bwrap cannot create a sandbox here (user namespaces?)"; return 1; }
  local auth m
  auth=$(opencode auth list 2>&1)
  m=$(default_model)
  if printf '%s' "$auth" | grep -q 'No authenticated integrations' && [ "${OPENCODE_ALLOW_FREE:-}" != 1 ]; then
    echo "not ready: OpenCode is not signed in (run 'opencode auth login'); only free models are available"; return 1
  fi
  [ -n "$m" ] || { echo "not ready: no default model found; set OPENCODE_SEAT_MODEL or pass --model (see '$0 models')"; return 1; }
  echo "ready: opencode $(opencode --version 2>/dev/null | awk '{print $NF}'), default model $m, sandbox ${OPENCODE_SANDBOX:-bwrap}"
}

case ${1:-} in
  check) [ $# -le 1 ] || [ "$*" = "check --provider opencode" ] || die 2 "unknown argument: $2"; check; exit $? ;;
  models) model_list | awk -F'\t' '{printf "%-50s %-5s effort: %s\n", $1, $3, ($2 == "" ? "(none)" : $2)}'; exit 0 ;;
esac

mode="" model="" effort=medium prompt="" last="" events="" session="" agent="" adds=()
while [ $# -gt 0 ]; do
  case $1 in
    --write) mode=write ;;
    --read) mode=read ;;
    --model|--effort|--prompt-file|--last-message|--events|--session|--agent|--add-dir|--provider)
      value "$1" "${2:-}"
      case $1 in
        --model) model=$2 ;; --effort) effort=$2 ;; --prompt-file) prompt=$2 ;; --last-message) last=$2 ;;
        --events) events=$2 ;; --session) session=$2 ;; --agent) agent=$2 ;; --add-dir) adds+=("$(realpath "$2")") ;;
        --provider) [ "$2" = opencode ] || die 2 "unknown provider: $2" ;;
      esac
      shift ;;
    *) die 2 "unknown argument: $1" ;;
  esac
  shift
done
[ -n "$mode" ] || die 2 "need --write or --read"
[ -s "$prompt" ] || die 2 "prompt file missing or empty: ${prompt:-<none>}"
command -v jq >/dev/null || die 2 "jq not found"

# Model and effort. OpenCode's effort is a per-model variant (model#variant); variant sets differ by
# model, so take the requested one if offered, else the nearest stronger one, else the strongest.
[ -n "$model" ] || model=$(default_model)
[ -n "$model" ] || die 2 "no model: pass --model or set OPENCODE_SEAT_MODEL (see '$0 models')"
if is_free "$model" && [ "${OPENCODE_ALLOW_FREE:-}" != 1 ]; then
  die 2 "$model is a free-tier model (prompts may be used for training); set OPENCODE_ALLOW_FREE=1 for throwaway code only"
fi
# NVIDIA's hosted models come under its API Trial Terms: evaluation only, and prompts may be used to
# improve its models. So they review, they never write code that ships.
case $model in nvidia/*)
  [ "$mode" = read ] || die 2 "$model is NVIDIA's free trial endpoint: reviews only, run it with --read"
  nvenv=${NVIDIA_ENV_FILE:-$HOME/.config/nvidia/agent.env}
  if [ -z "${NVIDIA_API_KEY:-}" ] && [ -r "$nvenv" ]; then set -a; . "$nvenv"; set +a; fi
  case ${NVIDIA_API_KEY:-} in ''|*YOUR_API_KEY*) die 2 "no NVIDIA key: the user enters NVIDIA_API_KEY in $nvenv themselves" ;; esac
  ;;
esac
case $effort in ultra) effort=max ;; esac
variant=""
if [ "${model#*#}" != "$model" ]; then
  variant=${model#*#}; model=${model%%#*}
else
  line=$(model_list | awk -F'\t' -v m="$model" '$1 == m')
  [ -n "$line" ] || fall_back "not listed"
  [ -n "$line" ] || die 2 "model unavailable: $model (see '$0 models')"
  IFS=, read -r -a offered <<< "$(printf '%s' "$line" | cut -f2)"
  if [ ${#offered[@]} -gt 0 ]; then
    want=-1; for i in "${!EFFORTS[@]}"; do [ "${EFFORTS[$i]}" = "$effort" ] && want=$i; done
    [ "$want" -ge 0 ] || die 2 "unsupported effort: $effort (${EFFORTS[*]})"
    best="" bestrank=99 top="" toprank=-1
    for v in "${offered[@]}"; do
      r=-1; for i in "${!EFFORTS[@]}"; do [ "${EFFORTS[$i]}" = "$v" ] && r=$i; done
      [ "$r" -ge 0 ] || continue
      [ "$r" -ge "$want" ] && [ "$r" -lt "$bestrank" ] && { best=$v; bestrank=$r; }
      [ "$r" -gt "$toprank" ] && { top=$v; toprank=$r; }
    done
    variant=${best:-$top}
  fi
fi

# Sandbox: the private server (--standalone) runs inside it, so every tool call does too.
work=$(pwd -P)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/opencode-seat.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
sandbox=()
if [ "${OPENCODE_SANDBOX:-on}" != off ]; then
  sandbox_ok || die 6 "bwrap cannot create a sandbox here; set OPENCODE_SANDBOX=off to run without one"
  sandbox=(bwrap --ro-bind / / --dev /dev --proc /proc --die-with-parent --new-session)
  for d in "$HOME/.local/share/opencode" "$HOME/.local/state/opencode" "$HOME/.cache/opencode"; do
    mkdir -p "$d"; sandbox+=(--bind "$d" "$d")
  done
  if [ "$mode" = write ]; then
    sandbox+=(--bind /tmp /tmp --bind "$work" "$work")
    for d in "${adds[@]}"; do sandbox+=(--bind "$d" "$d"); done
  fi
  sandbox+=(--bind "$tmp" "$tmp" --chdir "$work" --)
fi

echo "opencode-exec: model=$model effort=${variant:-n/a (model has no variants)} mode=$mode sandbox=${OPENCODE_SANDBOX:-bwrap}${session:+ session=$session}"
ev=${events:-$tmp/events.jsonl}
render='
  if .type == "text" then (.part.text // "")
  elif .type == "tool_use" then "▸ \(.part.tool): \((.part.state.input // {} | tostring)[0:200]) [\(.part.state.status // "")]"
  elif .type == "error" then "ERROR \(.error.type // ""): \(.error.message // (.error | tostring))"
  else empty end'
TMPDIR=$tmp timeout -k 30 "${OPENCODE_TIMEOUT:-3600}" "${sandbox[@]}" env TMPDIR="$tmp" \
  opencode run --standalone --format json --archived --auto -m "$model${variant:+#$variant}" \
  --title "seat: $(basename "$prompt")" ${session:+-s "$session"} ${agent:+--agent "$agent"} < "$prompt" 2>"$tmp/stderr" \
  | tee "$ev" | jq --unbuffered -rR 'fromjson? // empty | '"$render"
status=${PIPESTATUS[0]}

if [ "$status" -eq 124 ] || [ "$status" -eq 137 ]; then echo "opencode-exec: TIMED OUT after ${OPENCODE_TIMEOUT:-3600}s"; exit 3; fi

summary=$(jq -rRs '[split("\n")[] | fromjson? // empty] as $e
  | ($e | map(select(.type == "step_finish"))) as $f
  | ($f | last) as $l
  | { session: ($e | map(.sessionID // empty) | first // ""),
      reason: ($l.part.reason // ""),
      final: ([$e[] | select(.type == "text" and .part.messageID == $l.part.messageID) | .part.text] | join("\n")),
      errors: [$e[] | select(.type == "error") | "\(.error.type // ""): \(.error.message // (.error | tostring))"],
      steps: ($f | length),
      tin: ($f | map(.part.tokens.input // 0) | add // 0), tout: ($f | map(.part.tokens.output // 0) | add // 0),
      treason: ($f | map(.part.tokens.reasoning // 0) | add // 0), tcache: ($f | map(.part.tokens.cache.read // 0) | add // 0),
      cost: ($f | map(.part.cost // 0) | add // 0) }' "$ev")
get() { printf '%s' "$summary" | jq -r ".$1"; }
sid=$(get session)
echo "opencode-exec: session=$sid steps=$(get steps) tokens in=$(get tin) out=$(get tout) reasoning=$(get treason) cache_read=$(get tcache) cost=\$$(get cost)"

errors=$(printf '%s' "$summary" | jq -r '.errors[]')
if [ -n "$errors" ]; then
  echo "opencode-exec: errors: $errors"
  printf '%s' "$errors" | grep -qiE 'no-route|unavailable|not found' && { fall_back unavailable; exit 2; }
  printf '%s' "$errors" | grep -qiE "$LIMIT_RE" && { fall_back "usage limit"; echo "opencode-exec: USAGE LIMIT"; exit 4; }
  [ "$status" -ne 0 ] && exit "$status"; exit 1
fi
if [ "$status" -ne 0 ]; then
  echo "opencode-exec: opencode exited $status; stderr tail:"; tail -n 20 "$tmp/stderr"
  grep -qiE "$LIMIT_RE" "$tmp/stderr" && { fall_back "usage limit"; echo "opencode-exec: USAGE LIMIT"; exit 4; }
  exit "$status"
fi
final=$(get final)
if [ "$(get reason)" != stop ] || [ -z "${final//[[:space:]]/}" ]; then
  echo "opencode-exec: EMPTY OR CUT-OFF RESULT (last step reason '$(get reason)'): treat as not done"; exit 5
fi
[ -n "$last" ] && printf '%s\n' "$final" > "$last"
exit 0
