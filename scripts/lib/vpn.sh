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
