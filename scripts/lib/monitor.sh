#!/usr/bin/env bash

reconnect() {
    if ! vpn_pause; then return 1; fi
    printf '%s: %s Logging out, waiting %s seconds, then logging in.\n' "$(date +%T)" "$1" "$delay"
    logout_portal || :
    sleep "$delay"
    if login_portal; then
        printf 'Portal login confirmed.\n'
        vpn_restore_due=1
        vpn_restore
    else
        printf 'Login not confirmed; monitoring continues.\n' >&2
        return 1
    fi
}

monitor() {
    local today clock last_day='' failures=0 retry_after=0 portal_result active_vpn observation=''
    read -r today clock < <(date '+%F %H:%M')
    if [[ -n $reset_at && $clock > $reset_at ]]; then last_day=$today; fi
    printf 'Monitoring active. Press Control-C to stop.\n'
    while (( ! stop_requested )); do
