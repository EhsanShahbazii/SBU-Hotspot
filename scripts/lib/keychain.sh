#!/usr/bin/env bash

save_credentials() {
    local username password encoded
    IFS= read -r -p 'SBU Username: ' username || return 1
    IFS= read -rs -p 'Password: ' password || return 1
    printf '\n' >&2
    [[ -n $username && -n $password ]] || die 'Username and password must not be empty.'
    encoded=$(printf '%s\n%s' "$username" "$password" | base64 | tr -d '\n') || return 1
    printf 'add-generic-password -U -s %s -a portal -w %s\n' "$keychain_service" "$encoded" |
        security -i >/dev/null 2>&1 || return 1
