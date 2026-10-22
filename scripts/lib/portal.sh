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
            if (address !~ /^[0-9A-Fa-f:.]+$/ || length(address) > 45) address = ""
            if (volume ~ /^[0-9.]+[ A-Za-z]*\/[ ]*[0-9.]+[ A-Za-z]*$/ && duration ~ /^[0-9wdhms]+$/)
                printf "SBU_STATS\t%s\t%s\t%s\n", volume, duration, address
        }
    '
}

internet_ok() {
    local page
    page=$(curl -q "${curl_opts[@]}" --max-time 3 https://captive.apple.com/hotspot-detect.html) || return 1
    [[ $page == *'<TITLE>Success</TITLE>'* && $page == *'<BODY>Success</BODY>'* ]]
}

logout_portal() {
    curl -q "${curl_opts[@]}" --output /dev/null "$portal/logout?erase-cookie=on"
}

login_portal() {
    local username password result=0
    load_credentials || return 1
    printf '%s' "$password" | curl -q "${curl_opts[@]}" --output /dev/null \
        --data 'dst=&popup=true' --data-urlencode "username=$username" \
        --data-urlencode 'password@-' "$portal/login" || result=1
    unset password
    (( result == 0 )) && signed_in
}
