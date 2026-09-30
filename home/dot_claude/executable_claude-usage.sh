#!/usr/bin/env bash
# Claude plan usage for the status line (statusline.sh, next to this): the
# 5-hour session, the weekly limit and each model's own weekly limit (e.g.
# Fable), from the endpoint Claude Code's /usage reads. One request answers
# all of them; the answer is cached so the status lines of every open
# Claude Code session share one request every few minutes. Prints the cache
# as one line of JSON:
#   { version: 1, fetched_at, limits: { session | weekly | weekly_<model>:
#     { label, percent, resets_at, window_s } }, error?, retry_at? }
# Times are unix seconds; after a failed check the last good limits stay,
# with `error` saying why and `retry_at` when the next try is allowed.
#
#   claude-usage.sh            refresh a stale cache first, then print it
#   claude-usage.sh --cached   print at once; refresh a stale cache in the
#                              background (the status line can't wait)
#
# It reads the login Claude Code keeps: $CLAUDE_CONFIG_DIR/.credentials.json
# (default ~/.claude) on Linux, the login keychain on macOS (where the first
# read may ask to allow `security` access; "Always Allow" keeps it quiet).
# The token goes only to api.anthropic.com, on curl's stdin rather than its
# command line. It never renews the login: that rotates the refresh token
# and could sign Claude Code out, so an expired token waits until a Claude
# Code session renews it. Needs bash 3.2+, curl and jq.
set -euo pipefail

CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/claude-usage"
CACHE="$CACHE_DIR/usage.json"
LOCK="$CACHE_DIR/lock"
CREDENTIALS="${CLAUDE_CONFIG_DIR:-$HOME/.claude}/.credentials.json"
USAGE_URL="https://api.anthropic.com/api/oauth/usage"
MAX_AGE=60    # seconds a reading stays fresh
LOCK_STALE=60 # a lock older than this was left by a run that was killed

main() {
    mkdir -p "$CACHE_DIR"
    if [[ "${1:-}" == "--cached" ]]; then
        # A plain run in the background, off our stdout (or the status line
        # would wait for it). Job control gives it its own process group, so
        # it outlives the status line's (setsid would too, but macOS has none).
        if due; then
            set -m
            bash "${BASH_SOURCE[0]}" </dev/null >/dev/null 2>&1 &
            set +m
        fi
    elif due; then
        refresh
    fi
    print_cache
}

# Whether to ask again: there's no readable cache, or its reading is older
# than MAX_AGE and no failed check asked to wait longer.
due() {
    local rc=0
    [[ -s "$CACHE" ]] || return 0
    jq -e --argjson now "$(date +%s)" --argjson max "$MAX_AGE" \
        '(.retry_at // 0) <= $now and ($now - (.fetched_at // 0)) >= $max' \
        "$CACHE" >/dev/null 2>&1 || rc=$?
    # 1: fresh or waiting out a failure; anything else: unreadable, so ask.
    (( rc != 1 ))
}

# Under the lock, asks for new numbers and writes the cache. A run that
# finds the lock taken leaves the work to the one holding it.
refresh() {
    take_lock || return 0
    trap 'rmdir "$LOCK" 2>/dev/null || true' EXIT
    local now result old
    now=$(date +%s)
    if result=$(fetch_limits); then
        write_cache "$(jq -cn --argjson now "$now" --argjson limits "$result" \
            '{version: 1, fetched_at: $now, limits: $limits}')"
    else
        old=$(jq -c 'if type == "object" then . else {} end' "$CACHE" 2>/dev/null) || old=""
        [[ -n "$old" ]] || old='{}'
        write_cache "$(jq -cn --argjson now "$now" --argjson old "$old" --argjson err "$result" \
            '$old + {version: 1, error: $err.error, retry_at: ($now + $err.retry_s)}')"
    fi
}

# The cache, or an empty reading when there is none yet.
print_cache() {
    jq -c . "$CACHE" 2>/dev/null || printf '{"version":1}\n'
}

# Prints the limits as JSON, or on failure a JSON {error, retry_s} and
# returns 1.
fetch_limits() {
    local token="" expires=0 response status body
    IFS=$'\x1f' read -r token expires < <(credentials | jq -r \
        '[.claudeAiOauth.accessToken // "", (.claudeAiOauth.expiresAt // 0 | tostring)] | join("\u001f")' \
        2>/dev/null) || true
    [[ -n "$token" ]] || { fail "No Claude login found" 600; return 1; }
    if (( expires > 0 && expires / 1000 <= $(date +%s) + 60 )); then
        fail "Claude login expired; a Claude Code session renews it" 60
        return 1
    fi
    # -H @- reads the header from stdin: on the command line `ps` shows it.
    if ! response=$(printf 'Authorization: Bearer %s\n' "$token" | curl -sS --max-time 15 \
        -H @- -H 'anthropic-beta: oauth-2025-04-20' -w '\n%{http_code}' "$USAGE_URL" 2>/dev/null); then
        fail "Can't reach api.anthropic.com" 300
        return 1
    fi
    status=${response##*$'\n'}
    body=${response%$'\n'*}
    case "$status" in
        200) ;;
        401 | 403) fail "Claude login not accepted; a Claude Code session renews it" 300; return 1 ;;
        429) fail "Usage checks rate-limited; retrying in 10m" 600; return 1 ;;
        *) fail "Usage check failed (HTTP $status)" 300; return 1 ;;
    esac
    parse_limits <<<"$body" || { fail "Usage check returned no limits" 1800; return 1; }
}

# The response's `limits` list (session, weekly_all, weekly_scoped per
# model), else its older five_hour / seven_day fields. Fails when neither
# gives a number.
parse_limits() {
    jq -ce '
        def secs: if type == "string"
            then sub("\\.[0-9]+"; "") | sub("(\\+00:00|Z)$"; "Z") | (try fromdateiso8601 catch null)
            else null end;
        def slug: ascii_downcase | gsub("[^a-z0-9]+"; "_");
        def limit($label; $pct; $resets; $window):
            if ($pct | type) == "number"
            then {label: $label, percent: $pct, resets_at: ($resets | secs), window_s: $window}
            else null end;
        . as $r
        | reduce ($r.limits // [] | if type == "array" then .[] else empty end) as $l ({};
            if $l.kind == "session" then .session = limit("Session"; $l.percent; $l.resets_at; 18000)
            elif $l.kind == "weekly_all" then .weekly = limit("Weekly"; $l.percent; $l.resets_at; 604800)
            elif $l.kind == "weekly_scoped" and ($l.scope.model.display_name | type) == "string"
            then .["weekly_" + ($l.scope.model.display_name | slug)]
                = limit($l.scope.model.display_name; $l.percent; $l.resets_at; 604800)
            else . end)
        | .session //= limit("Session"; $r.five_hour.utilization; $r.five_hour.resets_at; 18000)
        | .weekly //= limit("Weekly"; $r.seven_day.utilization; $r.seven_day.resets_at; 604800)
        | with_entries(select(.value != null))
        | if length > 0 then . else null end' 2>/dev/null
}

# Claude Code's stored login JSON, or nothing. The file wins where it
# exists; on macOS the keychain item is "Claude Code-credentials" for
# $USER, suffixed with "-" and the first 8 hex digits of the config dir's
# sha256 when CLAUDE_CONFIG_DIR is set (as Claude Code names it).
credentials() {
    if [[ -r "$CREDENTIALS" ]]; then
        cat "$CREDENTIALS"
        return
    fi
    command -v security >/dev/null || return 0
    local service="Claude Code-credentials"
    if [[ -n "${CLAUDE_CONFIG_DIR:-}" ]]; then
        service+="-$(printf '%s' "$CLAUDE_CONFIG_DIR" | shasum -a 256 | cut -c1-8)"
    fi
    security find-generic-password -a "$USER" -s "$service" -w 2>/dev/null || true
}

# Replaces the cache in one step, so a reader never sees half a file.
write_cache() {
    jq -e 'type == "object" and .version == 1' <<<"$1" >/dev/null 2>&1 \
        || die "write_cache needs a version-1 JSON object, got: ${1:0:80}"
    local tmp
    tmp=$(mktemp "$CACHE_DIR/usage.XXXXXX")
    printf '%s\n' "$1" >"$tmp"
    mv -f "$tmp" "$CACHE"
}

# mkdir is atomic everywhere (flock isn't on macOS).
take_lock() {
    mkdir "$LOCK" 2>/dev/null && return 0
    (( $(date +%s) - $(mtime "$LOCK") > LOCK_STALE )) || return 1
    rmdir "$LOCK" 2>/dev/null || true
    mkdir "$LOCK" 2>/dev/null
}

# A file's modification time in unix seconds: GNU stat, else BSD stat.
mtime() {
    stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null || echo 0
}

# Prints a failed check as JSON: what went wrong and how long to wait.
fail() {
    jq -cn --arg error "$1" --argjson retry_s "$2" '{error: $error, retry_s: $retry_s}'
}

die() {
    printf 'claude-usage: %s\n' "$1" >&2
    exit 70
}

main "$@"
