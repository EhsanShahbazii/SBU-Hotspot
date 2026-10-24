#!/usr/bin/env bash

vpn_state() {
    local state processes
    if [[ $1 == custom ]]; then
        "$vpn_helper" status >/dev/null 2>&1
        return $?
    fi
    if [[ $1 == happ ]]; then
        processes=$(ps -axww -o comm= 2>/dev/null) || return 2
        [[ $processes =~ (^|$'\n')/Applications/Happ\.app/Contents/MacOS/(core|tun|tun2)($|$'\n') ]]
        return $?
    fi
    state=$(LC_ALL=C scutil --nc status "$1" 2>/dev/null) || return 2
    case ${state%%$'\n'*} in
        Connected) return 0 ;;
        Disconnected) return 1 ;;
        *) return 2 ;;
    esac
}

vpn_change() {
    local profile=$1 action=$2 expected=$3 state attempt
    if [[ $profile == custom ]]; then
        "$vpn_helper" "$action" >/dev/null 2>&1 || return 1
    elif [[ $profile == happ ]]; then
        local command=disconnect
        if [[ $action == start ]]; then command=connect; fi
        /usr/bin/open -g -b com.happ.www "happ://$command" >/dev/null 2>&1 || return 1
    else
        LC_ALL=C scutil --nc "$action" "$profile" >/dev/null 2>&1 || return 1
    fi
    for ((attempt=0; attempt<20; attempt++)); do
        vpn_state "$profile"
        state=$?
        (( state == expected )) && return 0
        sleep 1
    done
    return 1
}

vpn_profiles_up() {
    local profiles state line
    if [[ -n $vpn_helper ]]; then
        vpn_state custom
        state=$?
        case $state in
            0) printf 'custom\n' ;;
            1) return 0 ;;
            *) return 1 ;;
        esac
        return
    fi
    if [[ -d /Applications/Happ.app ]]; then
        vpn_state happ
        state=$?
        case $state in
            0) printf 'happ\n' ;;
            1) ;;
            *) return 1 ;;
        esac
    fi
    profiles=$(LC_ALL=C scutil --nc list 2>/dev/null) || return 1
    while IFS= read -r line; do
        if [[ $line =~ \((Connected|Connecting|Disconnecting)\)[[:space:]]+([[:xdigit:]-]+) ]]; then
            [[ ${BASH_REMATCH[1]} == Connected ]] || return 1
            printf '%s\n' "${BASH_REMATCH[2]}"
        fi
