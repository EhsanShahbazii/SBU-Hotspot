#!/usr/bin/env bash

vpn_state() {
    local state processes
    if [[ $1 == custom ]]; then
        "$vpn_helper" status >/dev/null 2>&1
        return $?
    fi
    if [[ $1 == happ ]]; then
        processes=$(ps -axww -o comm= 2>/dev/null) || return 2
        [[ $processes =~ (^|$'\n')/Applications/Happ\.app/Contents/MacOS/(core(/[^$'\n']+)?|tun|tun2)($|$'\n') ]]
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
    done <<< "$profiles"
    return 0
}

vpn_pause() {
    local profiles profile interfaces
    profiles=$(vpn_profiles_up) || {
        printf 'VPN status unknown; portal action aborted.\n' >&2
        return 1
    }
    if [[ -z $profiles && -z $vpn_helper ]]; then
        interfaces=$(scutil --nwi 2>/dev/null) || return 1
        interfaces=${interfaces##*Network interfaces:}
        interfaces=${interfaces%%$'\n'*}
        if [[ $interfaces =~ (^|[[:space:]])utun[0-9]+($|[[:space:]]) ]]; then
            printf 'Found an active tunnel that this script cannot control.\n' >&2
            return 1
        fi
    fi
    while IFS= read -r profile; do
        [[ -n $profile ]] || continue
        if ! vpn_change "$profile" stop 1; then
            printf 'Could not confirm VPN disconnect; portal action aborted.\n' >&2
            return 1
        fi
        if [[ " ${vpn_paused[*]} " != *" $profile "* ]]; then vpn_paused+=("$profile"); fi
        printf 'VPN temporarily disconnected.\n'
    done <<< "$profiles"
    return 0
}

vpn_restore() {
    local profile
    local remaining=()
    for profile in "${vpn_paused[@]}"; do
        if vpn_state "$profile" || vpn_change "$profile" start 0; then
            printf 'VPN reconnected.\n'
        else
            remaining+=("$profile")
            printf 'Could not confirm VPN reconnection.\n' >&2
        fi
    done
    vpn_paused=("${remaining[@]}")
    (( ${#vpn_paused[@]} == 0 )) || return 1
    vpn_restore_due=0
}
