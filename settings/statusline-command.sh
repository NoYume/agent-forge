#!/bin/bash
# Claude Code status line
# Shows: cwd (with ~ abbreviation) | git branch (+dirty indicator) | model | context usage | rate limits

input=$(cat)

# --- Colors (dimmed, since status line renders dimmed already) ---
C_RESET="\033[0m"
C_DIR="\033[36m"      # cyan
C_GIT_CLEAN="\033[32m" # green
C_GIT_DIRTY="\033[33m" # yellow
C_MODEL="\033[35m"    # magenta
C_CTX_LOW="\033[32m"   # green (low usage)
C_CTX_MID="\033[33m"   # yellow (mid usage)
C_CTX_HIGH="\033[31m"  # red (high usage)
C_RATE="\033[90m"     # gray
C_COST="\033[92m"     # bright green
C_SEP="\033[90m"      # gray separator

SEP=" ${C_SEP}|${C_RESET} "

# --- Current working directory (abbreviate home as ~) ---
cwd=$(echo "$input" | jq -r '.workspace.current_dir // .cwd // empty')
if [ -z "$cwd" ]; then
  cwd=$(pwd)
fi
case "$cwd" in
  "$HOME") dir_display="~" ;;
  "$HOME"/*) dir_display="~${cwd#$HOME}" ;;
  *) dir_display="$cwd" ;;
esac
dir_part="${C_DIR}${dir_display}${C_RESET}"

# --- Git branch with dirty indicator (gracefully handle non-git dirs) ---
git_part=""
if git -C "$cwd" -c core.fsmonitor=false --no-optional-locks rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  branch=$(git -C "$cwd" -c core.fsmonitor=false --no-optional-locks symbolic-ref --short HEAD 2>/dev/null)
  if [ -z "$branch" ]; then
    branch=$(git -C "$cwd" -c core.fsmonitor=false --no-optional-locks rev-parse --short HEAD 2>/dev/null)
  fi
  if [ -n "$branch" ]; then
    if [ -n "$(git -C "$cwd" -c core.fsmonitor=false --no-optional-locks status --porcelain 2>/dev/null)" ]; then
      git_part="${SEP}${C_GIT_DIRTY}${branch} *${C_RESET}"
    else
      git_part="${SEP}${C_GIT_CLEAN}${branch}${C_RESET}"
    fi
  fi
fi

# --- Model display name ---
model=$(echo "$input" | jq -r '.model.display_name // empty')
model_part=""
[ -n "$model" ] && model_part="${SEP}${C_MODEL}${model}${C_RESET}"

# --- Context window usage percentage (progress bar) ---
used_pct=$(echo "$input" | jq -r '.context_window.used_percentage // empty')
ctx_part=""
if [ -n "$used_pct" ]; then
  pct_int=$(printf '%.0f' "$used_pct")
  bar_len=10
  filled=$(( pct_int * bar_len / 100 ))
  [ "$filled" -gt "$bar_len" ] && filled=$bar_len
  [ "$filled" -lt 0 ] && filled=0
  empty=$(( bar_len - filled ))
  filled_str=$(printf '%*s' "$filled" '' | tr ' ' '█')
  empty_str=$(printf '%*s' "$empty" '' | tr ' ' '░')
  bar="${filled_str}${empty_str}"
  if [ "$pct_int" -ge 80 ]; then
    bar_color="$C_CTX_HIGH"
  elif [ "$pct_int" -ge 50 ]; then
    bar_color="$C_CTX_MID"
  else
    bar_color="$C_CTX_LOW"
  fi
  ctx_part=$(printf "${SEP}${bar_color}[%s] %d%%${C_RESET}" "$bar" "$pct_int")
fi

# --- Claude.ai rate limit usage (5h and 7d) ---
five=$(echo "$input" | jq -r '.rate_limits.five_hour.used_percentage // empty')
week=$(echo "$input" | jq -r '.rate_limits.seven_day.used_percentage // empty')
rate_str=""
if [ -n "$five" ]; then
  rate_str="5h:$(printf '%.0f' "$five")%"
fi
if [ -n "$week" ]; then
  if [ -n "$rate_str" ]; then
    rate_str="$rate_str 7d:$(printf '%.0f' "$week")%"
  else
    rate_str="7d:$(printf '%.0f' "$week")%"
  fi
fi
rate_part=""
[ -n "$rate_str" ] && rate_part="${SEP}${C_RATE}${rate_str}${C_RESET}"

# --- Session cost ---
cost=$(echo "$input" | jq -r '.cost.total_cost_usd // empty')
cost_part=""
if [ -n "$cost" ]; then
  cost_part=$(printf "${SEP}${C_COST}\$%.2f${C_RESET}" "$cost")
fi

printf "%b" "${dir_part}${git_part}${model_part}${ctx_part}${rate_part}${cost_part}\n"
