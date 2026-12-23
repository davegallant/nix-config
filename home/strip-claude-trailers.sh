#!/usr/bin/env bash
# commit-msg hook: drop Claude co-author trailers and "Generated with [Claude Code]"
# lines. Every failure path leaves the message untouched and exits 0.

msg=${1:-}
[ -f "$msg" ] || exit 0

# Whole lines only, so prose and quoted examples survive.
trailer='^co-authored-by:[[:space:]]*claude([^[:alpha:]<>][^<>]*)?<noreply@anthropic\.com>[[:space:]]*$'
# The leading class is the emoji: in the C locale its bytes are neither printable nor space.
footer='^([^[:print:][:space:]]+[[:space:]]*)?generated with \[claude code\](\([^)]*\))?\.?[[:space:]]*$'

LC_ALL=C grep -aqiE -e "$trailer" -e "$footer" -- "$msg" || exit 0

# Next to the message so mv is atomic; cp -p keeps the mode for shared repositories.
tmp=$(mktemp "$msg.XXXXXX") || exit 0
trap 'rm -f -- "$tmp"' EXIT
cp -p -- "$msg" "$tmp" || exit 0
LC_ALL=C grep -aviE -e "$trailer" -e "$footer" -- "$msg" >"$tmp" || exit 0

# Keep a message that would otherwise be empty, which git would refuse to commit.
[ -n "$(git stripspace --strip-comments <"$tmp")" ] || exit 0

mv -f -- "$tmp" "$msg"
exit 0
