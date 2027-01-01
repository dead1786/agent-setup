#!/usr/bin/env bash
export PATH="$HOME/bin:$PATH"
input=$(cat)
reset=$'\033[0m'; green=$'\033[32m'; yellow=$'\033[33m'; red=$'\033[31m'
model=$(echo "$input" | jq -r '.model.display_name // "Unknown"')
used_pct=$(echo "$input" | jq -r '.context_window.used_percentage // 0'); used_int=${used_pct%.*}; used_int=${used_int:-0}
bar=""; for ((i=0; i<used_int/10; i++)); do bar+="█"; done; for ((i=used_int/10; i<10; i++)); do bar+="░"; done
if [ "$used_int" -lt 50 ]; then bc=$green; elif [ "$used_int" -lt 80 ]; then bc=$yellow; else bc=$red; fi
pct_str() { local v=$1; [ -z "$v" ] && { echo "—"; return; }; v=${v%.*}; v=${v:-0}; local c=$green; [ "$v" -ge 50 ] && c=$yellow; [ "$v" -ge 80 ] && c=$red; echo "${c}${v}%${reset}"; }
five=$(echo "$input" | jq -r '.rate_limits.five_hour.used_percentage // empty')
seven=$(echo "$input" | jq -r '.rate_limits.seven_day.used_percentage // empty')
resets=$(echo "$input" | jq -r '.rate_limits.five_hour.resets_at // 0'); remain=$(( ${resets%.*} - $(date +%s) ))
five_str="5h: $(pct_str "$five")"; if [ -n "$five" ] && [ "$remain" -gt 0 ]; then five_str="$five_str ($((remain/3600))時$(((remain%3600)/60))分後重置)"; fi
dur=$(echo "$input" | jq -r '.cost.total_duration_ms // 0'); dur=$(( ${dur%.*} / 1000 ))
# thinking level (low … max) as Claude Code reports it, follows /effort; older versions and models without it: no segment
effort=$(echo "$input" | jq -r 'if (.effort | type) == "object" then .effort.level // "" elif (.effort | type) == "string" then .effort else "" end')
echo "🤖 ${model} │ 💭 ${bc}${bar}${reset} ${used_int}%${effort:+ │ 🧠 ${effort}}"
echo "📊 ${five_str} │ 7d: $(pct_str "$seven") │ ⏱️ $((dur/60))分$((dur%60))秒"
# weekly quota for the Telegram /status pace line: tgterm.py reads this file (nothing here is shown, errors are ignored)
agent_dir="${AGENT_SETUP_AGENT_DIR:-C:/AI/.agent}"
quota="$agent_dir/quota.json"
if [ -n "$seven" ] && [ -d "$agent_dir" ]; then
  tmp="$quota.$$.tmp"
  if echo "$input" | jq -c '{seven_day: .rate_limits.seven_day.used_percentage, resets_at: (.rate_limits.seven_day.resets_at // null), ts: now}' > "$tmp" 2>/dev/null; then
    mv -f "$tmp" "$quota" 2>/dev/null
  fi
  rm -f "$tmp" 2>/dev/null
fi
# context use for the watchdog's hand-over and new conversation (tgterm.py ctx_watch); only when Claude gives a number
ctx="$agent_dir/context.json"
if [ -d "$agent_dir" ]; then
  tmp="$ctx.$$.tmp"
  if echo "$input" | jq -c 'select((.context_window.used_percentage | type) == "number") | {used: .context_window.used_percentage, ts: now, session: (.session_id // null), transcript: (.transcript_path // null)}' > "$tmp" 2>/dev/null && [ -s "$tmp" ]; then
    mv -f "$tmp" "$ctx" 2>/dev/null
  fi
  rm -f "$tmp" 2>/dev/null
fi
# the same numbers once more per conversation: the two files above are shared, any other conversation on this computer
# overwrites them, and tgterm.py must only act on the one in the AI window
if [ -d "$agent_dir" ]; then
  out=$(echo "$input" | jq -r 'select(.session_id | type == "string") | ({used: .context_window.used_percentage, ts: now, session: .session_id, transcript: (.transcript_path // null), seven_day: .rate_limits.seven_day.used_percentage, resets_at: (.rate_limits.seven_day.resets_at // null)} | tojson), .session_id' 2>/dev/null)
  out=${out//$'\r'/}; sid=${out#*$'\n'}
  if [[ "$sid" =~ ^[A-Za-z0-9-]{8,64}$ ]]; then
    dir="$agent_dir/session-status"; file="$dir/$sid.json"; tmp="$file.$$.tmp"
    # a new conversation: the moment to drop files nobody wrote for 3 days (not on every draw)
    [ -e "$file" ] || { mkdir -p "$dir"; /usr/bin/find "$dir" -maxdepth 1 -type f -name '*.json*' -mtime +2 -delete; } 2>/dev/null
    { printf '%s\n' "${out%%$'\n'*}" > "$tmp" && mv -f "$tmp" "$file" || rm -f "$tmp"; } 2>/dev/null
  fi
fi
exit 0
