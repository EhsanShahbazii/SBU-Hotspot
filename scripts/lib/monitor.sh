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
        read -r today clock < <(date '+%F %H:%M')
        if (( vpn_restore_due )); then
            if (( SECONDS >= retry_after )); then
                vpn_restore
                retry_after=$((SECONDS + 15))
            fi
        elif [[ -n $reset_at && $today != "$last_day" && ( $clock == "$reset_at" || $clock > "$reset_at" ) ]]; then
            last_day=$today
            reconnect 'Daily reset.'
            observation=''
            failures=0
            retry_after=$((SECONDS + 45))
        else
            if [[ ${SBU_APP_WORKER:-} == 1 ]]; then signed_in --report-stats; else signed_in; fi
            portal_result=$?
            if (( portal_result == 0 )) && (( ${#vpn_paused[@]} )); then
                vpn_restore_due=1
                vpn_restore
            elif (( portal_result == 0 )) && internet_ok; then
                if [[ $observation != online ]]; then printf 'Internet connection is active.\n'; fi
                observation=online
                failures=0
                retry_after=0
            elif (( portal_result == 2 )) && { ! active_vpn=$(vpn_profiles_up) || [[ -z $active_vpn ]]; }; then
                if [[ $observation != waiting ]]; then printf 'Portal unreachable; waiting for campus network.\n'; fi
                observation=waiting
                failures=0
            else
                if [[ $observation != offline ]]; then printf 'Connection lost; checking.\n'; fi
                observation=offline
                ((failures += 1))
                if (( failures >= 2 && SECONDS >= retry_after )); then
                    reconnect 'Connection lost.'
                    observation=''
                    failures=0
                    retry_after=$((SECONDS + 45))
                fi
            fi
        fi
        (( stop_requested )) && break
        if [[ ${SBU_APP_WORKER:-} == 1 ]]; then
            local tick
            for ((tick=0; tick<interval && ! stop_requested; tick++)); do sleep 1; done
        else
            sleep "$interval"
        fi
    done
}
