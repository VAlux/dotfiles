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

# --- Reasoning effort (absent when the model has no effort setting) ---
effort=$(echo "$input" | jq -r '.effort.level // empty')

# --- Context usage ---
used=$(echo "$input" | jq -r '.context_window.used_percentage // empty')

# --- Rate limits (Claude.ai subscription) ---
five_pct=$(echo "$input" | jq -r '.rate_limits.five_hour.used_percentage // empty')
week_pct=$(echo "$input" | jq -r '.rate_limits.seven_day.used_percentage // empty')
five_reset=$(echo "$input" | jq -r '.rate_limits.five_hour.resets_at // empty')
week_reset=$(echo "$input" | jq -r '.rate_limits.seven_day.resets_at // empty')

# --- Bars ---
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

# Build output — line 1: dir (branch) model effort ctx; line 2: rate limits
printf "\033[34m%s\033[0m" "$dir"

if [ -n "$branch" ]; then
  printf " \033[36m(%s)\033[0m" "$branch"
fi

if [ -n "$model" ]; then
  printf " \033[35m%s\033[0m" "$model"
fi

if [ -n "$effort" ]; then
  printf " \033[2;35m%s\033[0m" "$effort"
fi

if [ -n "$used" ]; then
  ctx=$(printf "%.0f" "$used")
  ctx_color=$(level_color "$ctx")
  ctx_cells=$(filled_cells "$ctx")

  printf " \033[38;5;%smctx: " "$ctx_color"
  for (( i = 0; i < BAR_WIDTH; i++ )); do
    fg=$TRACK
    [ "$i" -lt "$ctx_cells" ] && fg=$ctx_color
    printf "\033[38;5;%sm█" "$fg"
  done
  printf " \033[38;5;%sm%s%%\033[0m" "$ctx_color" "$ctx"
fi

# --- Rate limits ---
# Format epoch seconds as local time (BSD date, then GNU date).
fmt_epoch() {
  LC_ALL=C date -r "$1" "$2" 2>/dev/null || LC_ALL=C date -d "@$1" "$2" 2>/dev/null
}

# Local calendar day number of an epoch, for counting days between two dates.
local_day() {
  local z; z=$(fmt_epoch "$1" +%z)
  echo $(( ($1 + ${z:0:1}(10#${z:1:2} * 3600 + 10#${z:3:2} * 60)) / 86400 ))
}

# Time left, rounded up to the minute: "2h 05m", or "45m" in the last hour.
time_left() {
  local m=$(( ($1 + 59) / 60 ))
  if [ "$m" -ge 60 ]; then printf "%dh %02dm" $(( m / 60 )) $(( m % 60 ))
  else printf "%dm" "$m"
  fi
}

# When a limit resets and how long that is from now: "→15:20 (2h 05m)" today,
# "→15 Dec (4d)" on a later date. The 5h limit always shows a time, as it can
# cross midnight. A reset in the past gets no time left; without a valid epoch
# this prints nothing.
print_reset() {
  local at=${1%%.*} window=$2 now days when left=""
  case $at in ''|*[!0-9]*) return ;; esac
  now=$(date +%s)
  days=$(( $(local_day "$at") - $(local_day "$now") ))
  if [ "$window" = 5h ] || [ "$days" -eq 0 ]; then
    when=$(fmt_epoch "$at" +%H:%M)
    [ "$at" -gt "$now" ] && left=$(time_left $(( at - now )))
  else
    when=$(fmt_epoch "$at" "+%e %b" | sed 's/^ *//')
    [ "$days" -gt 0 ] && left="${days}d"
  fi
  printf " \033[2m→%s\033[0m" "$when"
  [ -n "$left" ] && printf " (%s)" "$left"
}

# One limit: dim label, colored percentage, then its reset.
print_limit() {
  local label=$1 pct=$2 color=$3
  printf " \033[2m%s\033[0m \033[38;5;%sm%s%%\033[0m" "$label" "$color" "$pct"
  print_reset "$4" "$label"
}

if [ -n "$five_pct" ] || [ -n "$week_pct" ]; then
  five=$(printf "%.0f" "${five_pct:-0}")
  week=$(printf "%.0f" "${week_pct:-0}")
  five_color=$(level_color "$five")
  week_color=$(level_color "$week")
  five_cells=$(filled_cells "$five")
  week_cells=$(filled_cells "$week")

  # Two bars stacked in one text row: every cell is an upper-half block "▀".
  # Its foreground paints the top bar (5h), its background the bottom bar (7d).
  printf "\n"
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
