#!/usr/bin/env bash
# Claude Code status line: model, reasoning effort, and quota usage (5h,
# weekly, and a model's own weekly limit such as Fable) with an
# end-of-window pace projection (used% scaled by the fraction of the window
# elapsed). Receives session JSON on stdin;
# see https://code.claude.com/docs/en/statusline.md
main() {
    local model effort ctx_pct ctx_tokens cache_pct \
          fh_used fh_proj fh_out fh_reset sd_used sd_proj sd_out sd_reset \
          sc_name sc_used sc_proj sc_out sc_reset out
    # Unit-separator delimiter: bash `read` merges runs of IFS *whitespace*
    # (tab/space), which would collapse empty fields and shift columns.
    IFS=$'\x1f' read -r model effort ctx_pct ctx_tokens cache_pct \
        fh_used fh_proj fh_out fh_reset sd_used sd_proj sd_out sd_reset \
        sc_name sc_used sc_proj sc_out sc_reset < <(parse_input "$(plan_usage)")
    out="\033[1m${model}\033[0m"
    [[ -n "$effort" ]] && out+=" \033[2m·\033[0m \033[36m${effort}\033[0m"
    if [[ -n "$ctx_pct" ]]; then
        out+=" \033[2m·\033[0m \033[2mctx\033[0m $(pct "$ctx_pct")"
        [[ -n "$ctx_tokens" ]] && out+=" \033[2m($(fmt_tokens "$ctx_tokens"))\033[0m"
    fi
    [[ -n "$cache_pct" ]] && out+=" \033[2m·\033[0m \033[2mcache ${cache_pct}%\033[0m"
    [[ -n "$fh_used" ]] && out+=" \033[2m·\033[0m \033[2m5h\033[0m $(pct "$fh_used")$(proj "$fh_proj")"
    [[ -n "$fh_out" ]] && out+=" \033[31m⚠$(fmt_time "$fh_out")\033[0m"
    [[ -n "$fh_reset" ]] && out+=" \033[2m($(fmt_time "$fh_reset"))\033[0m"
    [[ -n "$sd_used" ]] && out+=" \033[2m·\033[0m \033[2mwk\033[0m $(pct "$sd_used")$(proj "$sd_proj")"
    [[ -n "$sd_out" ]] && out+=" \033[31m⚠$(fmt_time "$sd_out")\033[0m"
    [[ -n "$sd_reset" ]] && out+=" \033[2m($(fmt_time "$sd_reset"))\033[0m"
    [[ -n "$sc_used" ]] && out+=" \033[2m·\033[0m \033[2m${sc_name}\033[0m $(pct "$sc_used")$(proj "$sc_proj")"
    [[ -n "$sc_out" ]] && out+=" \033[31m⚠$(fmt_time "$sc_out")\033[0m"
    [[ -n "$sc_reset" ]] && out+=" \033[2m($(fmt_time "$sc_reset"))\033[0m"
    printf '%b' "$out"
}

# The plan-usage cache from claude-usage.sh (next to this script), or null.
# It answers at once; a stale cache refreshes in the background.
plan_usage() {
    local usage
    usage=$("$(dirname "${BASH_SOURCE[0]}")/claude-usage.sh" --cached </dev/null 2>/dev/null) || true
    printf '%s' "${usage:-null}"
}

# Extract one \x1f-separated line: model, effort, context usage (percent,
# absolute input tokens, cache hit ratio of the latest request), then
# used%/projected%/exhaustion/reset per quota window: 5h, weekly, and the
# first model-scoped weekly limit (with its name; its reset is left out
# when it's the weekly one's). 5h and weekly come from the session JSON's
# rate_limits, which Claude Code updates on every API response, so they
# are the most current while the session works. $1, the plan-usage cache
# (used while its reading is under 5 minutes old), fills in what that
# lacks: the model-scoped limit, both windows before the first response,
# and a window whose reset has passed while the session sat idle. Effort,
# context_window, and rate_limits fields are absent when unsupported
# (effort), before the first API response (context_window.current_usage,
# rate_limits), or on API-key billing (rate_limits); absent values become
# empty fields.
parse_input() {
    jq -r --argjson now "$(date +%s)" --argjson usage "$1" '
        def projected(w; len):
            if w.used_percentage == null or w.resets_at == null then null
            else ($now - (w.resets_at - len)) as $elapsed
            | if $elapsed <= 0 or $elapsed > len then null
              else w.used_percentage * len / $elapsed | round
              end
            end;
        def exhausted_at(w; len):
            if w.used_percentage == null or w.resets_at == null
               or w.used_percentage <= 0 then null
            else (w.resets_at - len) as $start
            | ($now - $start) as $elapsed
            | if $elapsed <= 0 or $elapsed > len then null
              else ($start + $elapsed * 100 / w.used_percentage | round) as $t
              # only meaningful if 100% is reached before the window resets
              | if $t <= w.resets_at then $t else null end
              end
            end;
        def cache_hit:
            (.context_window.current_usage // null) as $u
            | if $u == null then null
              else (($u.input_tokens // 0) + ($u.cache_creation_input_tokens // 0)
                    + ($u.cache_read_input_tokens // 0)) as $in
              | if $in <= 0 then null
                else ($u.cache_read_input_tokens // 0) * 100 / $in | round
                end
              end;
        # A cached limit in rate_limits form ({used_percentage, resets_at}).
        def window(l): if l == null then null
            else {used_percentage: l.percent, resets_at: l.resets_at} end;
        # A window Claude Code passed, unless its reset has already passed.
        def live(w): if w.used_percentage == null or (w.resets_at // $now + 1) <= $now
            then null else w end;
        (($now - ($usage.fetched_at // 0)) < 300) as $fresh
        | (if $fresh then $usage.limits // {} else {} end) as $cached
        | (live(.rate_limits.five_hour) // window($cached.session) // {}) as $fh
        | (live(.rate_limits.seven_day) // window($cached.weekly) // {}) as $sd
        | ([$cached | to_entries[] | select(.key | startswith("weekly_"))]
           | sort_by(.key) | first) as $scoped
        | (window($scoped.value) // {}) as $sc
        | [ (.model.display_name // .model.id // "?"),
          (.effort.level // ""),
          (.context_window.used_percentage // "" | if . == "" then . else round end),
          (.context_window.total_input_tokens // ""),
          (cache_hit // ""),
          ($fh.used_percentage // "" | if . == "" then . else round end),
          (projected($fh; 5*3600) // ""),
          (exhausted_at($fh; 5*3600) // ""),
          ($fh.resets_at // ""),
          ($sd.used_percentage // "" | if . == "" then . else round end),
          (projected($sd; 7*86400) // ""),
          (exhausted_at($sd; 7*86400) // ""),
          ($sd.resets_at // ""),
          ($scoped.value.label // "" | ascii_downcase),
          ($sc.used_percentage // "" | if . == "" then . else round end),
          (projected($sc; 7*86400) // ""),
          (exhausted_at($sc; 7*86400) // ""),
          (if $sc.resets_at == $sd.resets_at then "" else ($sc.resets_at // "") end)
        ] | join("\u001f")'
}

# Format a token count compactly: 68k above a thousand, raw below.
fmt_tokens() {
    if (( $1 >= 1000 )); then
        printf '%dk' $(( ($1 + 500) / 1000 ))
    else
        printf '%d' "$1"
    fi
}

# Format an epoch as HH:MM, prefixed with the weekday when it's more than
# 24h away (weekly-window times usually land on another day). GNU date
# takes -d @epoch; BSD/macOS date takes -r epoch.
fmt_time() {
    local fmt='+%H:%M'
    (( $1 - $(date +%s) >= 86400 )) && fmt='+%a %H:%M'
    date -d "@$1" "$fmt" 2>/dev/null || date -r "$1" "$fmt"
}

# Colorize a 0-100 usage percentage: green <50, yellow <80, red >=80.
pct() {
    local color=32
    (( $1 >= 80 )) && color=31 || { (( $1 >= 50 )) && color=33; }
    printf '\033[%dm%d%%\033[0m' "$color" "$1"
}

# Render a projected end-of-window percentage as a dim "→N%" suffix, red
# when over 100; empty input (projection not computable) renders nothing.
proj() {
    [[ -z "$1" ]] && return
    if (( $1 >= 100 )); then
        printf '\033[2m→\033[0m\033[31m%d%%\033[0m' "$1"
    else
        printf '\033[2m→%d%%\033[0m' "$1"
    fi
}

main
