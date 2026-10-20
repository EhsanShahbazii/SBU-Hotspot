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
