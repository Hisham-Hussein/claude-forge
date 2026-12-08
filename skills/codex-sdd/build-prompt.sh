#!/usr/bin/env bash
# Build a codex-sdd seat prompt file from the superpowers SDD templates plus this skill's templates.
# Usage (from the repo root of the plan's worktree; prints the prompt path):
#   build-prompt.sh implement PLAN N "Title" [RULINGS_FILE]
#   build-prompt.sh fix       PLAN N ROUND FINDINGS_FILE [RULINGS_FILE]
#   build-prompt.sh review    PLAN N BASE HEAD ROUND [RULINGS_FILE]
#   build-prompt.sh rereview  PLAN N FIX_BASE HEAD ROUND FINDINGS_FILE [RULINGS_FILE]
# Needs <workspace>/project-rules.md, filled in by the controller from templates/project-rules.md.
# Optional env: SPEC (binding spec path, named in every prompt).
set -euo pipefail
shopt -u patsub_replacement 2>/dev/null || true # bash 5.2+: '&' in a replacement would echo the match

HERE=$(cd "$(dirname "$0")" && pwd)
SDD=$(ls -d "$HOME"/.claude/plugins/cache/claude-plugins-official/superpowers/*/skills/subagent-driven-development 2>/dev/null | sort -V | tail -1)
[ -n "$SDD" ] || { echo "superpowers subagent-driven-development skill not found" >&2; exit 2; }

mode=${1:-}; plan=${2:-}; n=${3:-}
[ -n "$mode" ] && [ -r "$plan" ] && [ -n "$n" ] || { sed -n '3,8p' "$0" >&2; exit 2; }
W=$(bash "$SDD/scripts/sdd-workspace" "$plan")
W=${W#"$PWD"/}
RULES=$W/project-rules.md
[ -s "$RULES" ] || { echo "missing $RULES: fill templates/project-rules.md into it first" >&2; exit 2; }
! grep -q 'CONTROLLER:' "$RULES" || { echo "$RULES still has CONTROLLER placeholders" >&2; exit 2; }
mkdir -p "$W/logs"
BRIEF=$W/task-$n-brief.md
REPORT=$W/task-$n-report.md
[ -s "$BRIEF" ] || bash "$SDD/scripts/task-brief" "$plan" "$n" "$BRIEF" >/dev/null
SPEC_LINE=${SPEC:+ Spec (binding where the plan differs): \`$SPEC\`.}
need_file() { [ -f "${1:-}" ] && [ -s "$1" ] || { echo "$2 missing, empty or not a file: ${1:-<none>}" >&2; exit 2; }; }
rulings_line() { [ -z "${1:-}" ] || { need_file "$1" "rulings file"; echo "Controller rulings that bind this task: \`$1\`."; }; }

sdd_template() { # the prompt body of an SDD template, without its Agent-tool wrapper
  awk '/^```/{c++; next} c==1' "$SDD/$1" | sed -n '/prompt: |/,$p' | sed '1d; s/^    //'
}
fill() { # replace [KEY] with a value; values never contain '#'
  local text; text=$(cat); while [ $# -gt 1 ]; do text=${text//"[$1]"/$2}; shift 2; done; printf '%s\n' "$text"
}
reviewer_tail() { echo; cat "$RULES"; echo; echo "You are a read-only reviewer: your final message is the review. The Commits rule above does not apply to you. Implementers run focused tests and type-checks only; the controller runs the full suite after they report, so a missing package-suite run is not a finding."; }

case $mode in
  implement)
    title=${4:?title}; rulings=${5:-}; out=$W/task-$n-dispatch-1.md
    { echo "# Implement Task $n: $title"; echo
      echo "Read the task brief first; it is your requirements, with the exact values to use verbatim: \`$BRIEF\`.$SPEC_LINE"; echo
      [ -n "$rulings" ] && { rulings_line "$rulings"; echo; }
      cat "$RULES"; echo
      fill REPORT_FILE "\`$REPORT\`" WORKSPACE "$W" < "$HERE/templates/implementer-body.md"; } > "$out" ;;
  fix)
    round=${4:?round}; findings=${5:-}; rulings=${6:-}; out=$W/task-$n-fix-$round.md
    need_file "$findings" "findings file"; rl=$(rulings_line "$rulings")
    { echo "# Fix round $round for Task $n"; echo
      echo "Brief: \`$BRIEF\`. Report: \`$REPORT\`.$SPEC_LINE${rl:+ $rl}"; echo
      fill REPORT_FILE "\`$REPORT\`" WORKSPACE "$W" ROUND "$round" FINDINGS "$(cat "$findings")" < "$HERE/templates/fix-header.md"
      echo; cat "$RULES"; } > "$out" ;;
  review)
    base=${4:?base}; head=${5:?head}; round=${6:?round}; rulings=${7:-}
    diff=$W/task-$n-review-$round-diff.md; out=$W/task-$n-review-$round-prompt.md
    bash "$SDD/scripts/review-package" "$plan" "$base" "$head" "$diff" >/dev/null
    gc="The plan's Global Constraints, verbatim, are in the section 'Plan Global Constraints (verbatim)' at the end of this prompt.$SPEC_LINE"
    [ -n "$rulings" ] && gc="$gc $(rulings_line "$rulings")"
    { sdd_template task-reviewer-prompt.md | fill BRIEF_FILE "$BRIEF" REPORT_FILE "$REPORT" BASE_SHA "$base" \
        HEAD_SHA "$head" DIFF_FILE "$diff" GLOBAL_CONSTRAINTS "$gc"; reviewer_tail; } > "$out" ;;
  rereview)
    fixbase=${4:?fix base}; head=${5:?head}; round=${6:?round}; findings=${7:-}; rulings=${8:-}
    need_file "$findings" "findings file"; rl=$(rulings_line "$rulings")
    diff=$W/task-$n-rereview-$round-diff.md; out=$W/task-$n-rereview-$round-prompt.md
    bash "$SDD/scripts/review-package" "$plan" "$fixbase" "$head" "$diff" >/dev/null
    { sdd_template re-review-prompt.md | fill BRIEF_FILE "$BRIEF" REPORT_FILE "$REPORT" FIX_BASE_SHA "$fixbase" \
        HEAD_SHA "$head" DIFF_FILE "$diff" FINDINGS "$(cat "$findings")"
      [ -z "$SPEC_LINE$rl" ] || { echo; echo "Binding references:$SPEC_LINE${rl:+ $rl}"; }
      reviewer_tail; } > "$out" ;;
  *) sed -n '3,8p' "$0" >&2; exit 2 ;;
esac
# Lines inserted verbatim (findings, project rules) may quote placeholder names; skip them.
left=$(grep -vxF -f <(cat "$RULES" ${findings:+"$findings"}) "$out" \
  | grep -oE '\[(BRIEF_FILE|REPORT_FILE|BASE_SHA|HEAD_SHA|FIX_BASE_SHA|DIFF_FILE|GLOBAL_CONSTRAINTS|FINDINGS|WORKSPACE|ROUND)\]' \
  | sort -u | tr '\n' ' ' || true)
[ -z "$left" ] || { echo "unfilled placeholders in $out: $left" >&2; exit 3; }
echo "$out"
