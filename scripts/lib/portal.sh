#!/usr/bin/env bash

signed_in() {
    local page
    page=$(curl -q "${curl_opts[@]}" "$portal/status") || return 2
    [[ $page == *'/logout'* && $page != *'name="password"'* ]] || return 1
    if [[ ${1:-} == --report-stats ]]; then
        printf '%s\n' "$page" | portal_stats
    fi
    return 0
}

portal_stats() {
    LC_ALL=C awk '
        BEGIN { RS = "</tr>" }
        function cell(label, row) {
            row = $0
            if (!sub(".*" label "[[:space:]]*</td>[[:space:]]*<td[^>]*>", "", row)) return ""
            sub(/<\/td>.*/, "", row)
            gsub(/^[[:space:]]+|[[:space:]]+$/, "", row)
            return row
        }
        /bytes up\/down:/ { volume = cell("bytes up/down:") }
        /connected:/ { duration = cell("connected:") }
        /IP address:/ { address = cell("IP address:") }
        END {
