#!/usr/bin/env bash
# agy-exec.sh: run one Antigravity CLI (agy) turn headless, inside an OS sandbox, and return when it ends.
# Usage: agy-exec.sh check                 # ready / not ready, and the default model
#        agy-exec.sh models                # usable models and their effort variants
#        agy-exec.sh (--write|--read) [--model <base or full id>] [--effort <e>] [--add-dir <d>]...
#                    [--session <conversation id>] [--provider antigravity]
#                    --prompt-file <f> [--last-message <f>] [--events <f>]
# Runs in the current directory (the workspace). --read: the whole filesystem is read-only to the
# agent except agy's own state (~/.gemini, ~/.config/antigravity) and a private TMPDIR. --write: the
# workspace, /tmp and each --add-dir are writable too.
# Prints a readable transcript; --last-message saves the final message, --events the raw stream-json.
# Exit: 0 done, 2 bad arguments / empty prompt / model unavailable (nothing ran),
#       3 timed out (AGY_TIMEOUT s, default 3600), 4 usage limit, 5 empty or failed result,
#       6 sandbox unavailable, other non-zero = agy failed (read the transcript).
# Env: AGY_SEAT_MODEL (default base model, default gemini-4-carbon), AGY_SANDBOX=off (no sandbox).
set -uo pipefail

EFFORTS=(none minimal low medium high xhigh max)
die() { echo "agy-exec: $2" >&2; exit "$1"; }
value() { [ -n "${2:-}" ] && [ "${2#--}" = "$2" ] || die 2 "$1 needs a value"; }

# Usable models as "base<TAB>effort,effort" (agy's catalog; ids end in -<effort> when they have variants).
model_list() {
  agy models 2>/dev/null | awk -F'\t' 'NF >= 2 && $1 != "" {
    id = $1; base = id; eff = ""
    if (match(id, /-(none|minimal|low|medium|high|xhigh|max)$/)) { base = substr(id, 1, RSTART - 1); eff = substr(id, RSTART + 1) }
    if (!(base in seen)) { order[++n] = base; seen[base] = 1 }
    if (eff != "") v[base] = (v[base] == "" ? eff : v[base] "," eff)
  } END { for (i = 1; i <= n; i++) print order[i] "\t" v[order[i]] }'
}
default_model() { echo "${AGY_SEAT_MODEL:-gemini-4-carbon}"; }
state_dirs() { echo "$HOME/.gemini" "$HOME/.config/antigravity"; }
sandbox_ok() { [ "${AGY_SANDBOX:-on}" = off ] || bwrap --ro-bind / / --dev /dev --proc /proc true 2>/dev/null; }

check() {
  command -v agy >/dev/null || { echo "not ready: agy CLI not found"; return 1; }
  command -v jq >/dev/null || { echo "not ready: jq not found"; return 1; }
  command -v bwrap >/dev/null || [ "${AGY_SANDBOX:-on}" = off ] || { echo "not ready: bwrap (bubblewrap) not found"; return 1; }
  sandbox_ok || { echo "not ready: bwrap cannot create a sandbox here (user namespaces?)"; return 1; }
  [ -s "$HOME/.gemini/antigravity-cli/antigravity-oauth-token" ] || { echo "not ready: agy is not signed in (run 'agy' once interactively)"; return 1; }
  local list m
  list=$(model_list)
  [ -n "$list" ] || { echo "not ready: 'agy models' returned nothing (signed out or offline?)"; return 1; }
  m=$(default_model)
  printf '%s\n' "$list" | cut -f1 | grep -qxF "$m" || { echo "not ready: default model $m not offered (see '$0 models')"; return 1; }
  echo "ready: agy $(agy --version 2>/dev/null), default model $m, sandbox ${AGY_SANDBOX:-bwrap}"
}

case ${1:-} in
  check) [ $# -le 1 ] || [ "$*" = "check --provider antigravity" ] || die 2 "unknown argument: $2"; check; exit $? ;;
  models) model_list | awk -F'\t' '{printf "%-36s effort: %s\n", $1, ($2 == "" ? "(none)" : $2)}'; exit 0 ;;
esac

mode="" model="" effort=medium prompt="" last="" events="" session="" adds=()
while [ $# -gt 0 ]; do
  case $1 in
    --write) mode=write ;;
    --read) mode=read ;;
    --model|--effort|--prompt-file|--last-message|--events|--session|--add-dir|--provider)
      value "$1" "${2:-}"
      case $1 in
        --model) model=$2 ;; --effort) effort=$2 ;; --prompt-file) prompt=$2 ;; --last-message) last=$2 ;;
        --events) events=$2 ;; --session) session=$2 ;; --add-dir) adds+=("$(realpath "$2")") ;;
        --provider) [ "$2" = antigravity ] || die 2 "unknown provider: $2" ;;
      esac
      shift ;;
    *) die 2 "unknown argument: $1" ;;
  esac
  shift
done
[ -n "$mode" ] || die 2 "need --write or --read"
[ -s "$prompt" ] || die 2 "prompt file missing or empty: ${prompt:-<none>}"
command -v jq >/dev/null || die 2 "jq not found"

# Model and effort: agy encodes effort in the model id (gemini-4-carbon-high). A full id is used as
# given; a base name takes the requested effort if offered, else the nearest stronger, else the strongest.
case $effort in ultra) effort=max ;; esac
want=-1; for i in "${!EFFORTS[@]}"; do [ "${EFFORTS[$i]}" = "$effort" ] && want=$i; done
[ "$want" -ge 0 ] || die 2 "unsupported effort: $effort (${EFFORTS[*]})"
[ -n "$model" ] || model=$(default_model)
list=$(model_list)
[ -n "$list" ] || die 2 "'agy models' returned nothing: run '$0 check'"
line=$(printf '%s\n' "$list" | awk -F'\t' -v m="$model" '$1 == m')
if [ -n "$line" ]; then
  IFS=, read -r -a offered <<< "$(printf '%s' "$line" | cut -f2)"
  variant=""
  if [ ${#offered[@]} -gt 0 ]; then
    best="" bestrank=99 top="" toprank=-1
    for v in "${offered[@]}"; do
      r=-1; for i in "${!EFFORTS[@]}"; do [ "${EFFORTS[$i]}" = "$v" ] && r=$i; done
      [ "$r" -ge 0 ] || continue
      [ "$r" -ge "$want" ] && [ "$r" -lt "$bestrank" ] && { best=$v; bestrank=$r; }
      [ "$r" -gt "$toprank" ] && { top=$v; toprank=$r; }
    done
    variant=${best:-$top}
  fi
  full=$model${variant:+-$variant}
else
  # Not a base name: accept an exact full id (e.g. gemini-4-neon-xhigh).
  base=$(printf '%s' "$model" | sed -E 's/-(none|minimal|low|medium|high|xhigh|max)$//')
  v=${model#"$base"}; v=${v#-}
  printf '%s\n' "$list" | awk -F'\t' -v b="$base" -v v="$v" '$1 == b && ("," $2 ",") ~ ("," v ",") {f=1} END {exit !f}' \
    || die 2 "model unavailable: $model (see '$0 models')"
  full=$model variant=$v
fi

# Sandbox.
work=$(pwd -P)
tmp=$(mktemp -d "${TMPDIR:-/tmp}/agy-seat.XXXXXX")
trap 'rm -rf "$tmp"' EXIT
sandbox=()
if [ "${AGY_SANDBOX:-on}" != off ]; then
  sandbox_ok || die 6 "bwrap cannot create a sandbox here; set AGY_SANDBOX=off to run without one"
  sandbox=(bwrap --ro-bind / / --dev /dev --proc /proc --die-with-parent --new-session)
  for d in $(state_dirs); do mkdir -p "$d"; sandbox+=(--bind "$d" "$d"); done
  if [ "$mode" = write ]; then
    sandbox+=(--bind /tmp /tmp --bind "$work" "$work")
    for d in "${adds[@]}"; do sandbox+=(--bind "$d" "$d"); done
  fi
  sandbox+=(--bind "$tmp" "$tmp" --chdir "$work" --)
fi
adddirs=(); for d in "${adds[@]}"; do adddirs+=(--add-dir "$d"); done
# agy takes the prompt only as an argument (no stdin); one argument is capped near 128 KB, so a larger
# prompt is handed over as a pointer to the file, which the sandbox leaves readable.
if [ "$(wc -c < "$prompt")" -le 100000 ]; then
  ptext=$(cat "$prompt")
else
  ptext="Your full instructions are in the file $(realpath "$prompt"). Read that whole file first (in parts if it is long), then follow it exactly. Your final message is what it asks you to return."
fi

echo "agy-exec: model=$full effort=${variant:-n/a (model has no variants)} mode=$mode sandbox=${AGY_SANDBOX:-bwrap}${session:+ session=$session}"
ev=${events:-$tmp/events.jsonl}
render='
  if .event == "step_update" then .step_update as $s
    | if $s.step_type == "agent_response" and $s.state == "DONE" then empty
      elif $s.step_type == "agent_response" then ($s.text_delta // empty)
      elif $s.step_type == "tool" and $s.state != "ACTIVE" then
        "\n▸ \($s.tool_name // ""): \(($s.tool_info.parameters // {} | tostring)[0:200]) [\($s.state)]\(if $s.tool_info.error then " " + ($s.tool_info.error.message // "" | tostring)[0:200] else "" end)\n"
      else empty end
  elif .event == "error" or .error then "\nERROR: \(.error // . | tostring)\n"
  else empty end'
TMPDIR=$tmp timeout -k 30 "${AGY_TIMEOUT:-3600}" "${sandbox[@]}" env TMPDIR="$tmp" \
  agy -p="$ptext" --model "$full" --output-format stream-json --dangerously-skip-permissions \
  --disable-slash-commands "${adddirs[@]}" ${session:+--conversation "$session"} < /dev/null 2>"$tmp/stderr" \
  | tee "$ev" | jq --unbuffered -jR 'fromjson? // empty | '"$render"
status=${PIPESTATUS[0]}
echo

if [ "$status" -eq 124 ] || [ "$status" -eq 137 ]; then echo "agy-exec: TIMED OUT after ${AGY_TIMEOUT:-3600}s"; exit 3; fi

result=$(jq -cR 'fromjson? // empty | select(.event == "result") | .result' "$ev" | tail -1)
get() { printf '%s' "$result" | jq -r "$1 // empty"; }
sid=$(get .conversation_id)
[ -n "$sid" ] || sid=$(jq -rR 'fromjson? // empty | .. | .conversation_id? // empty' "$ev" | head -1)
echo "agy-exec: session=$sid status=$(get .status) tokens in=$(get .usage.input_tokens) out=$(get .usage.output_tokens) thinking=$(get .usage.thinking_tokens) cache_read=$(get .usage.cache_read_tokens) seconds=$(get .duration_seconds)"

LIMIT_RE='RESOURCE_EXHAUSTED|usage limit|rate.?limit|quota|too many requests|429|limit reached'
if [ "$(get .status)" != SUCCESS ]; then
  msg="$(printf '%s' "$result" | jq -c 'del(.response)' 2>/dev/null) $(tail -n 20 "$tmp/stderr")"
  echo "agy-exec: run did not succeed: $msg"
  printf '%s' "$msg" | grep -qiE "$LIMIT_RE" && { echo "agy-exec: USAGE LIMIT"; exit 4; }
  printf '%s' "$msg" | grep -qiE 'model.*(not found|unavailable|invalid)' && exit 2
  [ "$status" -ne 0 ] && exit "$status"; exit 5
fi
if [ "$status" -ne 0 ]; then echo "agy-exec: agy exited $status; stderr tail:"; tail -n 20 "$tmp/stderr"; exit "$status"; fi
final=$(get .response)
[ -n "${final//[[:space:]]/}" ] || { echo "agy-exec: EMPTY RESULT: treat as not done"; exit 5; }
if [ -n "$last" ]; then mkdir -p "$(dirname "$last")" && printf '%s\n' "$final" > "$last" || { echo "agy-exec: cannot write $last"; exit 1; }; fi
exit 0
