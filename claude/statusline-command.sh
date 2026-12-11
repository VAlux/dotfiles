#!/usr/bin/env bash
# Claude Code status line — inspired by Spaceship prompt style
# Receives JSON on stdin from Claude Code

input=$(cat)

# --- Directory ---
cwd=$(echo "$input" | jq -r '.workspace.current_dir // .cwd')
dir=$(basename "$cwd")

# --- Git branch ---
branch=$(git -C "$cwd" --no-optional-locks symbolic-ref --short HEAD 2>/dev/null)

# --- Model ---
model=$(echo "$input" | jq -r '.model.display_name // ""')

# --- Context usage ---
used=$(echo "$input" | jq -r '.context_window.used_percentage // empty')

# --- Rate limits (Claude.ai subscription) ---
five_pct=$(echo "$input" | jq -r '.rate_limits.five_hour.used_percentage // empty')
week_pct=$(echo "$input" | jq -r '.rate_limits.seven_day.used_percentage // empty')
five_reset=$(echo "$input" | jq -r '.rate_limits.five_hour.resets_at // empty')
week_reset=$(echo "$input" | jq -r '.rate_limits.seven_day.resets_at // empty')

# Build output — dir [branch] · model · ctx · rate limits
printf "\033[34m%s\033[0m" "$dir"

if [ -n "$branch" ]; then
  printf " \033[36m(%s)\033[0m" "$branch"
fi

if [ -n "$model" ]; then
  printf " \033[35m%s\033[0m" "$model"
fi

if [ -n "$used" ]; then
  printf " \033[33mctx:%.0f%%\033[0m" "$used"
fi

# --- Rate-limit bars ---
# Two bars stacked in one text row: every cell is an upper-half block "▀".
# Its foreground paints the top bar (5h), its background the bottom bar (7d).
BAR_WIDTH=10
TRACK=238 # unfilled cells

# 256-color code for a usage percentage: green, then amber, then red.
level_color() {
  local p=$1
  if [ "$p" -ge 85 ]; then echo 167
  elif [ "$p" -ge 60 ]; then echo 179
  else echo 114
  fi
}

# Number of filled cells for a percentage, clamped to the bar width.
filled_cells() {
  local c=$(( ($1 * BAR_WIDTH + 50) / 100 ))
  [ "$c" -gt "$BAR_WIDTH" ] && c=$BAR_WIDTH
  echo "$c"
}

# Format epoch seconds as local time (BSD date, then GNU date).
fmt_epoch() {
  LC_ALL=C date -r "$1" "$2" 2>/dev/null || LC_ALL=C date -d "@$1" "$2" 2>/dev/null
}

# When a limit resets: "14:30" today, "15 Dec" on a later date. The 5h limit is
# always a time, as it can cross midnight. Prints nothing without a valid epoch.
reset_label() {
  local at=${1%%.*} window=$2
  case $at in ''|*[!0-9]*) return ;; esac
  if [ "$window" = 5h ] || [ "$(fmt_epoch "$at" +%F)" = "$(date +%F)" ]; then
    fmt_epoch "$at" +%H:%M
  else
    fmt_epoch "$at" "+%e %b" | sed 's/^ *//'
  fi
}

# One limit: dim label, colored percentage, dim reset.
print_limit() {
  local label=$1 pct=$2 color=$3 reset
  reset=$(reset_label "$4" "$label")
  printf " \033[2m%s\033[0m \033[38;5;%sm%s%%\033[0m" "$label" "$color" "$pct"
  [ -n "$reset" ] && printf " \033[2m→%s\033[0m" "$reset"
}

if [ -n "$five_pct" ] || [ -n "$week_pct" ]; then
  five=$(printf "%.0f" "${five_pct:-0}")
  week=$(printf "%.0f" "${week_pct:-0}")
  five_color=$(level_color "$five")
  week_color=$(level_color "$week")
  five_cells=$(filled_cells "$five")
  week_cells=$(filled_cells "$week")

  printf " "
  for (( i = 0; i < BAR_WIDTH; i++ )); do
    fg=$TRACK; bg=$TRACK
    [ -n "$five_pct" ] && [ "$i" -lt "$five_cells" ] && fg=$five_color
    [ -n "$week_pct" ] && [ "$i" -lt "$week_cells" ] && bg=$week_color
    printf "\033[38;5;%s;48;5;%sm▀" "$fg" "$bg"
  done
  printf "\033[0m"

  [ -n "$five_pct" ] && print_limit 5h "$five" "$five_color" "$five_reset"
  [ -n "$five_pct" ] && [ -n "$week_pct" ] && printf " "
  [ -n "$week_pct" ] && print_limit 7d "$week" "$week_color" "$week_reset"
fi

echo ""
