#!/usr/bin/env bash
# Use only verified artifacts, even when a mirror returns a successful HTML page.
fetch() {
    local output=$1 digest=$2 url
    shift 2
    if [[ -s $output ]] && printf '%s  %s\n' "$digest" "$output" | sha256sum -c -; then return; fi
    for url in "$@"; do
        if curl -fsSL --connect-timeout 10 --speed-time 20 --speed-limit 1024 --max-time 300 --retry 1 --retry-all-errors "$url" -o "$output" &&
           printf '%s  %s\n' "$digest" "$output" | sha256sum -c -; then return; fi
    done
    echo "No verified download for $output" >&2
    return 1
}
