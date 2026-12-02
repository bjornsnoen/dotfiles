#!/usr/bin/env bash
# Claude Code status line: model, directory, git branch, context use and rate-limit quotas.
# Claude Code passes session JSON on stdin; see https://code.claude.com/docs/en/statusline
set -e

input="$(cat)"

IFS=$'\x1f' read -r model dir ctx five five_reset week week_reset < <(
  jq --raw-output '[
    (.model.display_name // "?"),
    (.workspace.current_dir // .cwd // ""),
    (.context_window.used_percentage // "" | tostring),
    (.rate_limits.five_hour.used_percentage // "" | tostring),
    (.rate_limits.five_hour.resets_at // "" | tostring),
    (.rate_limits.seven_day.used_percentage // "" | tostring),
    (.rate_limits.seven_day.resets_at // "" | tostring)
  ] | join("\u001f")' <<<"$input"
)

reset=$'\033[0m'
dim=$'\033[2m'
purple=$'\033[35m'
cyan=$'\033[36m'

# Color a percentage green/yellow/red by how close it is to the limit.
level() {
  local pct="${1%.*}"
  if [ "$pct" -ge 80 ]; then
    printf '\033[31m'
  elif [ "$pct" -ge 50 ]; then
    printf '\033[33m'
  else
    printf '\033[32m'
  fi
}

# Format an epoch timestamp with BSD (macOS) or GNU date.
when() {
  local epoch="$1"
  local format="$2"
  date -r "$epoch" "+$format" 2>/dev/null || date --date="@$epoch" "+$format"
}

quota() {
  local label="$1"
  local pct="$2"
  local resets="$3"
  local format="$4"
  [ -n "$pct" ] || return 0
  printf ' %s·%s %s %s%.0f%%%s' "$dim" "$reset" "$label" "$(level "$pct")" "$pct" "$reset"
  if [ -n "$resets" ]; then
    printf ' %s↻ %s%s' "$dim" "$(when "$resets" "$format")" "$reset"
  fi
}

line="${purple}${model}${reset} ${dim}·${reset} ${dir/#$HOME/~}"

branch="$(git -C "$dir" symbolic-ref --short --quiet HEAD 2>/dev/null || true)"
if [ -n "$branch" ]; then
  line+=" ${cyan} ${branch}${reset}"
fi

if [ -n "$ctx" ]; then
  line+="$(printf ' %s·%s ctx %s%.0f%%%s' "$dim" "$reset" "$(level "$ctx")" "$ctx" "$reset")"
fi

line+="$(quota 5h "$five" "$five_reset" '%H:%M')"
line+="$(quota 7d "$week" "$week_reset" '%a %H:%M')"

printf '%s\n' "$line"
